-- 110: the sales report's ways in (Tim, 11:57am to 12:04pm NZDT 27 December 2026, ending "Build it"). NOT applied. Written and tested on the
-- local stand-in only (tests/report-ways-in-rollback.js, report-ways-in-race.js, report-ways-in-practice.sql). The brief: REPORT-WAYS-IN-PLAN.md.
--   Tim's emails open the report with nothing to fill in. Everyone else gives a name and an email, and the report opens at once on that
--   phone. The email then carries a link that proves the email is theirs and gets them back in later. A sign-up is a lead straight away.
--
-- THE RULES
--   What is typed proves nothing. The phone has a code of its own (report_token), never the emailed link's (report_email_token, 078). The typed
--     email (email_ask) is on the sign-up only: never on a person, never matched, until its link is opened (report_email_proven).
--   A code never moves between rows, and a sign-up whose report is open never changes its email. "Use a different email" is the form again, with the
--     form's own limits: always a new row, a new code and a fresh report, whatever is so of the old email (report_phone_moved tells Tim).
--   Neither code hears of the other. The link is told what was answered, never the address or the mobile (078). The phone is not told that the link
--     was opened, nor what was given through it (phone_says), until it opens the link itself. Nor can it touch a number given there (report_texts_apart).
--   Another phone with an email whose lead is OPEN is a repeat: a row of its own, no person or lead, and the door's answer is the same. When it opens
--     the emailed link under the SAME name it is the same person (report_repeat_join). Under ANOTHER name (report_other) it is someone else for good:
--     Tim sees them from the first tap, and nothing they give is put down as the first person's.
--   A stop is never lost: no request with one is deleted, and one whose request takes another number is kept (report_text_page_stopped). It ends every
--     request of that person's (report_texts_rows): never one card that says stopped while another number of theirs goes on. A stopped number that
--     somebody else types is sent nothing, and they are told what they would be of any number (report_text_quiet).
--   A text to a number typed inside the report counts with the forms: ten a day by network, all together (report_net_text).
--
-- report_public_open_from, report_public_photos_from and report_public_notice are the service role's only; nobody can call the small ones. The
--   changed functions are otherwise word for word the live ones (create or replace keeps owner, grants, security definer and search_path), 19:
--   report_public_signup, report_signup_guard, report_signup_wall, report_signup_join, report_email_proven, report_public_report,
--   report_public_report_kept, report_public_more, report_public_texts, report_texts_shown, report_texts_page, report_public_text_open,
--   report_text_proven, report_text_page_stopped, report_public_text_email, report_public_mailed, agent_report_signups, agent_report_follow, agent_report_moves.
--
-- LOCK ORDER. The network's lock first (report-net:<net>: the forms, and the texts card but for a stop), with nothing else held. Then the email's
--   (report-signup:<email>), before any row: the form, "Send it again" and the first open of the emailed link alike. "Send it again" then holds its own
--   sign-up, for no key update, which a form only pointing at that row never waits for. Tim's rows are taken without waiting, inside a block that lets go and tries
--   again, then answers "busy" with nothing made. A known email never answers "busy" where a new one would not: a line in a lead's notes is left out
--   when Tim has that lead just then, and a call's step is tried again once his email about it has gone. A stop on the page takes the number's
--   text-stop lock before any request row, as text_stop_number and "turn back on" do.
-- UNDO: the door and the page go back; the database can stay. Only if the live functions themselves are put back: drop report_signups_instant_check
--   and report_signups_reach_check with them, or every new sign-up stops. What the old functions then do with these rows is in the brief (Undo).

-- 1. the columns
alter table public.report_signups add column if not exists instant_at timestamptz;
alter table public.report_signups add column if not exists repeat_of uuid references public.report_signups(id) on delete cascade;
alter table public.report_signups add column if not exists phone_says jsonb;
alter table public.report_signups add column if not exists texts_row uuid references public.report_signups(id) on delete set null;
alter table public.report_signups add column if not exists tell_tim boolean not null default false;
alter table public.report_texts add column if not exists by_mail boolean not null default false;
alter table public.report_signups add constraint report_signups_instant_check check ((instant_at is null or email_ask is not null) and (repeat_of is null or (instant_at is not null and email is null and lead_id is null and contact_id is null))
  and (phone_says is null or (jsonb_typeof(phone_says) = 'object' and email_proven_at is not null)));
comment on column public.report_signups.instant_at is 'When the report opened at once on an email typed (110). The email is not confirmed until email_proven_at.';
comment on column public.report_signups.repeat_of is 'The sign-up that already had the email typed (110): this row is one phone''s only, never a person or a lead.';
comment on column public.report_signups.phone_says is 'The email was confirmed on another device (110): what the phone that typed it has answered itself, which is all it is told, and tx_suburbs, the suburbs of its texts as it knows them once the link has changed them. Emptied when it opens the emailed link.';
comment on column public.report_signups.texts_row is 'The companion row (110): a number the phone that signed up gave after its emailed link had given another (report_texts_apart). Kept for good, so one stop ends both.';
comment on column public.report_signups.tell_tim is 'The email was confirmed on a lead Tim had closed, and he has not been emailed yet (110).';
comment on column public.report_texts.by_mail is 'This number was given through the emailed link (110): never told to the phone that typed the email.';
alter table public.text_log drop constraint text_log_check2;   -- a page's stop kept as a note (report_text_page_stopped), and a first or call text that was not sent because its number is stopped (report_public_texts)
alter table public.text_log add constraint text_log_check2 check (status <> 'note' or (purpose = any (array['stop', 'stop_lifted', 'page_stop', 'report_first', 'report_call']) and to_norm ~ '^\+642[0-9]{7,9}$'));
create index if not exists report_signups_email_ask on public.report_signups (email_ask) where email_ask is not null;
create index if not exists report_signups_repeat_of on public.report_signups (repeat_of) where repeat_of is not null;
-- a form sign-up may have only the email typed
alter table public.report_signups drop constraint report_signups_reach_check;
alter table public.report_signups add constraint report_signups_reach_check check (email is not null or (way_in <> 'report' and mobile is not null and mobile_norm is not null) or (email_ask is not null and instant_at is not null));
-- 078's "one sign-up a mobile among those behind the wall": the same words as report_signup_wall below
drop index public.report_signups_mobile_no_email;
create unique index report_signups_mobile_no_email on public.report_signups (mobile_norm) where email is null and email_proven_at is null and instant_at is null;
alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind in ('info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change', 'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad',
  'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide', 'report_texts', 'report_text_open', 'report_text_cap', 'report_text_warn', 'report_text_refused', 'report_reader', 'report_reader_photos'));   -- 110: the last two

-- 2. the small rules, each in one place
-- the tags that are Tim's emails. A courtesy, not a lock: the tag is in the link
create or replace function public.report_tag_reader(t text) returns boolean language sql immutable set search_path to 'public' as $$
  select public.report_tag_clean(t) in ('email', 'newsletter', 'activepipe') or public.report_tag_clean(t) ~ '^(email|activepipe)-'
$$;
-- the sign-up that already has this email, while its lead is there and OPEN: the one it is confirmed on; else one that has proven it; else the
-- first still waiting to be confirmed. Once Tim has closed the lead, whoever gives the email next is new (a sign-up, person, lead and link of
-- their own), so nobody is ever lost in a closed lead. The older sign-up's own links go on working
create or replace function public.report_signup_known(p_email text) returns public.report_signups language sql stable security definer set search_path to 'public' as $$
  select s.* from public.report_signups s join public.leads l on l.id = s.lead_id and l.status = 'open' where s.repeat_of is null
    and ((s.email = p_email and s.opened_at is not null) or (s.email_ask = p_email and (s.email_proven_at is not null or s.instant_at is not null)))
   order by (s.email is not distinct from p_email) desc, (s.email_proven_at is not null) desc, s.created_at, s.id limit 1
$$;
-- the emailed link's code for a row: the known sign-up's own, when this is a repeat. (068's sign-ups have the one code, only ever emailed)
create or replace function public.report_mail_code(s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when k.email_token_hash is null then public.report_token(k.id) else public.report_email_token(k.id, k.email_ask) end from public.report_signups k where k.id = coalesce(s.repeat_of, s.id)
$$;
-- is this the code of a phone that typed an email, and has not opened its link itself
create or replace function public.report_phone_only(p_token text, s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.instant_at is not null and s.token_hash = public.report_token_hash(p_token) and (s.email_proven_at is null or s.phone_says is not null)
$$;
-- the row as that code may see it: the phone, once the email is confirmed on another device, sees only what it said itself, and no confirmed email
create or replace function public.report_seen(p_token text, s public.report_signups) returns public.report_signups language sql stable security definer set search_path to 'public' as $$
  select (jsonb_populate_record(s, case when s.phone_says is not null and s.token_hash = public.report_token_hash(p_token) then s.phone_says || '{"email": null, "email_proven_at": null, "consent": false}' else '{}' end)).*
$$;
-- WHOSE TEXTS a code's card is about, when the sign-up has a companion row (texts_row, report_texts_apart). A phone that only typed the email: its own
-- number, whatever the link has done. Once it has opened the link both codes are the same person's, with one card: never one that is stopped while the
-- other goes on; then the phone's own, or the link's own, but on the phone a number that is on before one still waiting for its text to be tapped.
-- p_call: the numbers for a call, the code's own first
create or replace function public.report_texts_row(p_token text, s public.report_signups, p_call boolean default false) returns uuid language sql stable security definer set search_path to 'public' as $$
  select case when s.texts_row is null then s.id when public.report_phone_only(p_token, s) then s.texts_row
    else coalesce((select x.signup_id from public.report_texts x where x.signup_id in (s.id, s.texts_row) and (p_call or x.kind = 'sold')
      order by not p_call and x.status = 'stopped', not p_call and s.token_hash = public.report_token_hash(p_token) and x.status <> 'checked', (x.signup_id = s.texts_row) = (s.token_hash = public.report_token_hash(p_token)) desc limit 1), s.id) end
$$;
-- 078: the emailed link never sees a number the phone gave (on or off only), or turns its stopped texts back on
create or replace function public.report_texts_hidden(p_token text, s public.report_signups, p_call boolean default false) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.token_hash <> public.report_token_hash(p_token) and (s.mobile is not null or exists (select 1 from public.report_texts x where x.signup_id = public.report_texts_row(p_token, s, p_call) and not x.by_mail))
$$;
-- is an "Ask Tim to call me" still waiting. A repeat's ask is a step on the known lead, so that is where it is looked for
create or replace function public.report_call_now(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.report_call_open(case when s.repeat_of is null then s else jsonb_populate_record(s, jsonb_build_object('lead_id', (select k.lead_id from public.report_signups k where k.id = s.repeat_of))) end)
$$;
-- the email typed on a sign-up that really is not confirmed: nothing once it is, here or on another sign-up of the same lead (two goals joined)
create or replace function public.report_email_typed(s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when s.email is null and s.email_proven_at is null and s.instant_at is not null
    and not exists (select 1 from public.report_signups o where o.lead_id = s.lead_id and o.id <> s.id and public.report_signup_email(o) = s.email_ask) then s.email_ask end
$$;
-- may what the phone typed be put on this person: only on the record its own sign-up made, with nobody else's joined into it since
create or replace function public.report_signup_own(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.crm_contacts x where x.id = p_contact and x.created_at >= s.created_at)
     and not exists (select 1 from public.crm_contacts d where d.custom->>'joined_to' = p_contact::text)
$$;
-- WHO TYPED IT. Two names are one person's when the first and the last each read the same but for capitals, spaces and accents
create or replace function public.report_name_key(s public.report_signups) returns text language sql immutable set search_path to 'public' as $$
  select regexp_replace(normalize(lower(s.first_name || '|' || s.last_name), NFKD), '[\u0300-\u036f\s]', '', 'g')
$$;
-- a repeat under another name: someone else with that email (a partner, or whoever really has it). It stays a row of its own for good, and nothing it
-- gives is ever put down as the first person's
create or replace function public.report_other(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.report_signups k where k.id = s.repeat_of and public.report_name_key(k) <> public.report_name_key(s))
$$;
-- a repeat under the same name whose phone has opened the emailed link: the same person, so it is their report from then on
create or replace function public.report_joined(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.repeat_of is not null and s.email_proven_at is not null and not public.report_other(s)
$$;
-- every row a stop with this code ends: all the texts asked for on the sign-up, its companion and the person's other phones that have opened the link.
-- With them, the same on any other sign-up of theirs, the same confirmed email under the same name (a lead Tim closed, then the form again).
-- A phone that only typed the email: its own only. (Someone else with that email, report_other: their own row only)
create or replace function public.report_texts_rows(p_token text, s public.report_signups) returns uuid[] language sql stable security definer set search_path to 'public' as $$
  select case when public.report_phone_only(p_token, s) or public.report_other(s) then array[public.report_texts_row(p_token, s)]
    else (select array_agg(x.id) from public.report_signups k join public.report_signups x on x.id in (k.id, k.texts_row) or (x.repeat_of = k.id and public.report_joined(x))
        where k.id = coalesce(s.repeat_of, s.id) or (k.repeat_of is null and public.report_name_key(k) = public.report_name_key(s)
          and public.report_signup_email(k) = (select public.report_signup_email(b) from public.report_signups b where b.id = coalesce(s.repeat_of, s.id)))) end
$$;
-- the name to greet with. A phone reads the name typed on it. The email and its link go to whoever has that email, so when it has been given under
-- two names they greet nobody by name. (Never told to a phone that only typed the email)
create or replace function public.report_greet(p_token text, s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when (s.token_hash = public.report_token_hash(p_token) and s.email_token_hash is not null)
    or not exists (select 1 from public.report_signups r where (r.email = coalesce(s.email, s.email_ask) or r.email_ask = coalesce(s.email, s.email_ask)) and public.report_name_key(r) <> public.report_name_key(s)) then s.first_name end
$$;
-- what the door needs once that is done: phone, this phone's code; token, the emailed link's, for the email only; id, this phone's row, where a
-- failed send is kept. An address is sent at most 3 of these a day: past that the report still opens, and nothing more is sent
create or replace function public.report_link_send(s public.report_signups) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare mailn text := public.offer_net('mail:' || s.email_ask); capped boolean := public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3;
begin
  if not capped then perform public.report_hit('report_send', mailn); end if;
  return jsonb_build_object('ok', true, 'send', not capped, 'id', s.id, 'phone', public.report_token(s.id), 'token', public.report_mail_code(s),
    'first_name', (select public.report_greet(null, k) from public.report_signups k where k.id = coalesce(s.repeat_of, s.id)), 'email', s.email_ask, 'contact', public.report_look()->'contact') || case when capped then jsonb_build_object('reason', 'already_sent') else '{}'::jsonb end;
end $$;
-- A NUMBER ITS HOLDER HAS STOPPED on their report, and that has these texts on nowhere: typed by anyone else, it is as on the sale texts' own form. Nothing is
-- sent, and the page is told what it is told of any number. In place of the text goes a note for Tim, which counts as a text only while it is stopped
create or replace function public.report_text_quiet(p_e164 text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.report_text_page_stopped(p_e164) and not exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'checked')
$$;
create or replace function public.report_text_unsent(p_req uuid, p_e164 text, p_purpose text) returns void language sql security definer set search_path to 'public' as $$
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status) values (p_e164, 'No text went: whoever has this number has stopped these texts.', p_purpose, 'report_texts', p_req, 'note')
$$;
-- 078's limits on the forms by network: 5 in 10 minutes, 10 a day, and 20 a day from one IPv6 /48, whichever /64 in it
create or replace function public.report_net_full(n text, nw text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.offer_hit_count('report_signup', n, null, interval '10 minutes') + public.offer_hit_count('report_spam', n, null, interval '10 minutes') >= 5
      or public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 10
      or (nw is not null and public.offer_hit_count('report_wide', nw, null, interval '1 day') >= 20)
$$;
-- A TEXT TO A NUMBER TYPED INSIDE THE REPORT (the texts card, or a call) counts as filling in a form, in the same count: may it go, and counted if so. The
-- first on a sign-up made from this network today is that form's own, counted already, so it only brings the count forward (never into the
-- ten minutes): ten people at an open home all get theirs, and forms and cards together never pass ten a day. (report_public_texts has the network's lock)
create or replace function public.report_net_text(s public.report_signups, n text, nw text) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if s.way_in = 'report' and s.net_hash = n and s.created_at > now() - interval '1 day' and public.offer_hit_count('report_texts', 'form:' || s.id::text, null, interval '2 days') = 0 then
    update public.offer_hits set at = greatest(at, now() - interval '10 minutes') where id = (select h.id from public.offer_hits h where h.kind = 'report_signup' and h.net = n and h.at > now() - interval '1 day' order by h.at, h.id limit 1);
    if found then perform public.report_hit('report_texts', 'form:' || s.id::text); return true; end if;
  end if;
  if public.report_net_full(n, nw) then return false; end if;
  perform public.report_hit('report_signup', n);
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  return true;
end $$;
-- one dated line in a lead's notes. A nicety (Tim sees every row it is about on the lead): left out while he has that lead, past 10 a day, or once the
-- notes are long
create or replace function public.report_lead_line(p_lead uuid, p_line text) returns void language plpgsql security definer set search_path to 'public' as $$
declare nt text; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select coalesce(x.notes, '') into nt from public.leads x where x.id = p_lead for no key update nowait;
  if nt is null or position(pre || p_line in nt) > 0 or length(nt) > 15000 or (length(nt) - length(replace(nt, pre, ''))) / length(pre) >= 10 then return; end if;
  update public.leads set notes = concat_ws(E'\n', nullif(nt, ''), pre || p_line) where id = p_lead;
exception when lock_not_available then null;
end $$;
-- from a repeat, on the known lead: that it is there, under its name, and (p_words) what it gave. A companion row is no other phone
create or replace function public.report_known_note(s public.report_signups, p_words text default null) returns void language sql security definer set search_path to 'public' as $$
  select public.report_lead_line((select k.lead_id from public.report_signups k where k.id = s.repeat_of), case when exists (select 1 from public.report_signups k where k.texts_row = s.id) then ': another number from the phone that signed up.'
    else case when s.email_proven_at is null then ', not' else ',' end || ' confirmed: another phone gave the email ' || s.email_ask || ' as ' || s.first_name || ' ' || s.last_name || '.' end || coalesce(' It ' || left(p_words, 700), ''))
$$;
-- "Use a different email" is the form again: a new sign-up like any other, with the phone's old code beside it (p_old). When that code is a report's
-- that opened at once on another email, Tim gets a line on the lead it leaves, and "Same person?" on the new one unless a question waits there
-- already. Nothing of it is ever in the answer; whatever he has just then is left out
create or replace function public.report_phone_moved(p_old text, s public.report_signups) returns void language plpgsql security definer set search_path to 'public' as $$
declare o public.report_signups; k public.report_signups; cid uuid;
begin
  select * into o from public.report_signups where token_hash = public.report_token_hash(p_old) and instant_at is not null and email_ask <> s.email_ask;
  select * into k from public.report_signups where id = coalesce(o.repeat_of, o.id);
  if k.lead_id is null then return; end if;
  perform public.report_lead_line(k.lead_id, ': the phone that gave the email ' || o.email_ask || ' as ' || o.first_name || ' ' || o.last_name || ' has since given another email, ' || s.email_ask || '.');
  if s.lead_id is null or public.report_other(o) then return; end if;
  -- (the record its own sign-up made, or the one Tim's "Same person" has put on the lead since)
  select x.id into cid from public.crm_contacts x where x.id in (k.contact_id, (select l.contact_id from public.leads l where l.id = k.lead_id)) and x.archived_at is null and x.id <> s.contact_id
   order by x.id = k.contact_id desc limit 1 for key share nowait;
  if cid is not null then
    update public.person_links set doubt = 'Same phone as ' || o.first_name || ' ' || o.last_name || ', who first gave another email. Check whether they are the same person.', doubt_contact_id = cid, updated_at = now()
     where source = 'lead' and source_id = s.lead_id and doubt is null;
  end if;
exception when lock_not_available then null;
end $$;
-- and "Ask Tim to call me" from a repeat: a step due now on the known lead, so it is on Needs you, under the name that asked. One open step a lead:
-- Tim's own keeps his words and only comes forward; the report's own follow-up says who else asked, and goes on after as before. What became of it,
-- for his email: step, file, closed (or the lead is gone), busy. p_opened: that phone has just opened the emailed link, so the step's words say so
create or replace function public.report_known_step(s public.report_signups, p_opened boolean default false) returns text language plpgsql security definer set search_path to 'public' as $$
declare l public.leads; t public.crm_tasks; nm text := s.first_name || ' ' || s.last_name; own text := 'Call ' || nm || ': asked on another phone'; more text := '. Another phone asked for a call too'; nc text := ', not confirmed'; ttl text;
begin
  select x.* into l from public.leads x where x.id = (select k.lead_id from public.report_signups k where k.id = s.repeat_of) for no key update nowait;
  if l.status is distinct from 'open' then return 'closed'; end if;
  if l.became_file_at is not null then return 'file'; end if;
  select * into t from public.crm_tasks where lead_id = l.id and done_at is null for no key update nowait;
  if p_opened then
    ttl := case when public.report_other(s) then replace(replace(t.title, own || nc, own), more || nc || ': ' || nm, more || ': ' || nm)
      else replace(replace(t.title, own || nc, 'Call them: they asked from the sales report'), more || nc || ': ' || nm, '') end;
  else
    if l.contact_id is not null then perform 1 from public.crm_contacts where id = l.contact_id for key share nowait; end if;
    if l.property_id is not null then perform 1 from public.properties where id = l.property_id for key share nowait; end if;
    if s.email_proven_at is not null then nc := ''; end if;
    if t.id is null then insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values (left(own || nc, 200), now(), l.contact_id, l.property_id, 'sales_report', l.id); return 'step'; end if;
    if (t.source like 'report\_trail:%' or t.title like 'Call them: they asked from the sales report%' or t.title like 'Call %: asked on another phone%') and position(nm in t.title) = 0 then ttl := t.title || more || nc || ': ' || nm; end if;
    update public.crm_tasks set due_at = now() where id = t.id and (due_at is null or due_at > now());
  end if;
  if ttl <> t.title then
    update public.crm_tasks set title = left(ttl, 200) where id = t.id;
    update public.crm_tasks set source = t.source where id = t.id;   -- (new words make a step Tim's own, report_trail_mine; these aren't his)
  end if;
  return 'step';
exception when lock_not_available then return 'busy';
end $$;
-- A number given through the emailed link before the phone that typed the email has opened it: that phone's own texts and mobile go on a row of
-- their own from then on (the companion: a repeat; texts_row; its code is never given out), so neither takes the other's place or loses its stop
create or replace function public.report_texts_apart(p_id uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare nid uuid := gen_random_uuid();
begin
  insert into public.report_signups (id, token_hash, first_name, last_name, via, way_in, tag, net_hash, email_ask, email_token_hash, email_asked_at, instant_at, opened_at, repeat_of)
  select nid, public.report_token_hash(public.report_token(nid)), x.first_name, x.last_name, x.via, 'report', x.tag, x.net_hash, x.email_ask, public.report_token_hash(public.report_email_token(nid, x.email_ask)), now(), now(), now(), x.id from public.report_signups x where x.id = p_id and x.phone_says is not null and x.texts_row is null;
  if found then update public.report_signups set texts_row = nid where id = p_id; end if;
end $$;
-- A REPEAT WHOSE PHONE HAS OPENED THE EMAILED LINK. The same name: its answers, call and texts go on the known sign-up and its lead, each where that
-- has none; texts with no room there stay on the repeat's row, with their stop and their yes. Another name: only Tim's notes and step change, to
-- say it is confirmed. Nothing waits: when Tim has the lead nothing is changed, and the next opening does it
create or replace function public.report_repeat_join(p_id uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare x public.report_signups; k public.report_signups; r public.report_texts; other boolean; asked boolean; p jsonb; w text;
begin
  select * into x from public.report_signups where id = p_id for update nowait;
  select * into k from public.report_signups where id = x.repeat_of for update nowait;
  if k.lead_id is null then return; end if;
  perform 1 from public.leads where id = k.lead_id for no key update nowait;
  other := public.report_other(x);
  if x.more_at is not null and not other then
    -- through report_public_more, with the emailed link's code: only what they have none of, an address always (a second one is a line), and the call
    -- while it is waiting, with whether Tim was emailed about it
    asked := public.report_call_now(x) and not public.report_call_now(k);
    p := jsonb_strip_nulls(jsonb_build_object('address', nullif(x.address, ''), 'timing', case when k.timing is null then x.timing end, 'call', case when asked then 'true' end, 'away', case when k.own_away is null then x.own_away end)
      || case when k.own_home is null and x.own_home like 'in %' then jsonb_build_object('own', 'here', 'own_in', substr(x.own_home, 4)) when k.own_home is null then jsonb_build_object('own', x.own_home) else '{}' end);
    if p <> '{}' and public.report_public_more(public.report_mail_code(k), '', p)->>'ok' is distinct from 'true' then raise exception using errcode = 'lock_not_available', message = 'The lead is busy'; end if;
    if asked then update public.report_signups set call_asked_at = x.call_asked_at, call_mailed_at = x.call_mailed_at, call_mail_error = x.call_mail_error where id = k.id; end if;
  end if;
  if x.call_asked_at is not null then perform public.report_known_step(x, true); end if;
  -- its lines in the notes are confirmed now (unless someone else gave something under the same name and email)
  if not exists (select 1 from public.report_signups o where o.repeat_of = k.id and o.email_proven_at is null and public.report_name_key(o) = public.report_name_key(x) and (o.more_at is not null or exists (select 1 from public.report_texts t where t.signup_id = o.id))) then
    w := ' confirmed: another phone gave the email ' || x.email_ask || ' as ' || x.first_name || ' ' || x.last_name || '.';
    update public.leads set notes = replace(notes, ', not' || w, ',' || replace(w, 'confirmed:', 'confirmed since:')) where id = k.lead_id and position(', not' || w in notes) > 0;
  end if;
  if other then return; end if;
  update public.report_signups set wants_update = wants_update or x.wants_update, mainly = coalesce(mainly, x.mainly) where id = k.id;
  for r in select * from public.report_texts where signup_id = x.id for update nowait loop
    if exists (select 1 from public.report_texts t where t.signup_id = k.id and t.kind = r.kind) or (k.phone_says is not null and public.report_texts_hidden(public.report_mail_code(k), k)) then continue; end if;
    update public.report_texts set signup_id = k.id, by_mail = k.phone_says is not null, proven_at = null where id = r.id;
    if k.phone_says is not null then perform public.report_texts_apart(k.id); end if;
    if r.checked_at is not null then perform public.report_text_proven(r.id); end if;   -- the checked number on their record
  end loop;
  update public.report_signups set address = '', timing = null, own_home = null, own_away = null, call_asked_at = null, call_mailed_at = null, call_mail_error = null, more_at = null where id = x.id;
exception when lock_not_available then null;
end $$;

-- 3. the changed functions (and report_public_notice, beside report_public_mailed)
CREATE OR REPLACE FUNCTION public.report_signup_wall(s report_signups)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select s.email is null and s.email_proven_at is null and s.instant_at is null   -- 110: an email given opens it at once
$function$;

CREATE OR REPLACE FUNCTION public.report_texts_shown(p_token text, s report_signups)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- 110: whose texts (report_texts_row); the numbers for a call, the code's own; and hidden, each in one place. A phone that only typed the email is
  -- not told that the link has changed its suburbs
  select x || jsonb_build_object('call_mobile', y->'call_mobile', 'call_checked', y->'call_checked')
      || case when public.report_phone_only(p_token, s) and s.phone_says ? 'tx_suburbs' then jsonb_build_object('suburbs', s.phone_says->'tx_suburbs', 'suburb', s.phone_says->'tx_suburbs'->0) else '{}'::jsonb end
      || case when public.report_texts_hidden(p_token, s) then jsonb_build_object('mobile', null, 'call_mobile', null, 'hidden', true) else '{}'::jsonb end
    from public.report_texts_state(public.report_texts_row(p_token, s)) x, public.report_texts_state(public.report_texts_row(p_token, s, true)) y
$function$;

-- 110: and a stop whose request has taken another number since (a note in the texts' log), until someone who has proven that number turns it on
CREATE OR REPLACE FUNCTION public.report_text_page_stopped(p_e164 text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'stopped' and x.checked_at is not null)
    or exists (select 1 from public.text_log g where g.to_norm = p_e164 and g.status = 'note' and g.purpose = 'page_stop'
      and not exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'checked' and x.consent_at > g.created_at))
$function$;

CREATE OR REPLACE FUNCTION public.report_texts_page(s report_signups)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('texts', public.report_texts_state(s.id), 'suburbs', coalesce((select c.teaser->'suburbs' from public.report_cache c where c.id = 1), '{}'::jsonb), 'groups', public.report_groups(),
    'look', jsonb_build_object('contact', public.report_look()->'contact'),
    'more', jsonb_build_object('call', public.report_call_now(s), 'off', s.lead_id is null and s.repeat_of is null, 'email', public.report_signup_email(s) is not null,
      'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away, 'address', s.address <> ''))   -- 079: which are answered, never the address or the suburb. 110: a repeat has no lead of its own
$function$;

CREATE OR REPLACE FUNCTION public.report_signup_guard(n text, nw text, p_stamp text, p_spam boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare age interval;
begin
  perform pg_advisory_xact_lock(hashtext('report-net:' || n));   -- 110: one at a time for a network, taken before anything else (report_public_texts the same), so forms and cards sent together cannot pass the limits
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  -- a sign-up never opened goes 30 days after its last email (its link stops working; nothing was made from it)
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  -- the full report asked for by email and never opened: that link stops working after 30 days and the email is let go (078)
  update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null
   where id = any (array(select x.id from public.report_signups x where x.email_proven_at is null and x.instant_at is null and x.email_asked_at < now() - interval '30 days' for update skip locked));   -- 110: never one whose report opened at once: that link is theirs to keep   -- (once, not for each row)
  if public.report_net_full(n, nw) then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;   -- 110: the same limits, in one place, for the texts card too (report_net_text)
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
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_signup(p jsonb, p_net text, p_spam boolean DEFAULT false, p_wide text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); fn text; ln text; em text; mo text; mn text; ml text; vi text; tg text; wants boolean; g jsonb;   -- 078: age moved to the guard
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;   -- an IPv6 caller's /48 (the door gives it), else none
  s public.report_signups; nid uuid;   -- 110: the emailed link is made in report_link_send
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
  perform public.report_hit('report_signup', n);   -- 110: counted first, whatever comes of it
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  -- 110: the report opens at once, with a code of this phone's own: a sign-up with its person and lead, or, when an open lead has the email, a
  -- repeat. The one wait is for the email's lock, holding nothing; the rest is taken without waiting and tried again (LOCK ORDER)
  for i in 1 .. 8 loop
    begin
      perform pg_advisory_xact_lock(hashtext('report-signup:' || em));   -- one email at a time
      nid := gen_random_uuid();
      insert into public.report_signups (id, token_hash, first_name, last_name, mobile, mobile_norm, mainly, wants_update, via, tag, net_hash, email_ask, email_token_hash, email_asked_at, instant_at, opened_at, repeat_of)
      values (nid, public.report_token_hash(public.report_token(nid)), fn, ln, mo, mn, ml, wants, vi, tg, n, em, public.report_token_hash(public.report_email_token(nid, em)), now(), now(), now(), (public.report_signup_known(em)).id) returning * into s;
      if s.repeat_of is null then perform public.report_signup_join(nid); select * into s from public.report_signups where id = nid;   -- the lead, straight away
      elsif public.report_other(s) then perform public.report_known_note(s); end if;   -- another name on the same email: Tim sees it now
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;   -- nothing made: the page tries again
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  if p ? 'old' then perform public.report_phone_moved(p->>'old', s); end if;   -- "Use a different email": for Tim only
  return public.report_link_send(s);
end $function$;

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
    -- 110: and the report's own form, with an email nobody has confirmed yet. It is the same for them: always a NEW person, and the email is not
    -- on their record until its link is opened (report_email_proven). A repeat is never a person or a lead.
    if s.repeat_of is not null then raise exception 'A repeat has no lead'; end if;
    if s.way_in = 'report' then
      if s.instant_at is null then raise exception 'Their email is not known'; end if;
    elsif not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false) then raise exception 'Their number is not checked'; end if;   -- 110: elsif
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
  -- 110: whoever the question is about is only pointed at, so held only against being removed, and never waited for
  if dc is not null then perform 1 from public.crm_contacts where id = dc for key share nowait; end if;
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

CREATE OR REPLACE FUNCTION public.report_email_proven(p_id uuid, p_hash text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; x public.person_links; hops int; em text; nm text; other uuid; onm text; osame boolean; words text; ml text; note text;
  onlead boolean := false; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  for i in 1 .. 8 loop
    begin
      -- everything is read after its lock, inside the block (a retry reads it all afresh); none of these waits (see report_public_more)
      select * into s from public.report_signups where id = p_id for update nowait;
      if s.id is null or s.email_token_hash is distinct from p_hash then return 'closed'; end if;
      if s.email_proven_at is not null then return 'done'; end if;
      if s.instant_at is null and s.email_asked_at < now() - interval '30 days' then return 'closed'; end if;   -- 110: a report that opened at once: their link is theirs to keep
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
        if k.id is not null and k.archived_at is null and (public.report_signup_reach(s, k.id) or (s.instant_at is not null and s.way_in = 'report')) then c := k; end if;   -- 110: the form's own person had no email to know them by; Tim's "Same person" says who they are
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
    contact_id = case when onlead then c.id else contact_id end,
    -- 110: what the phone that typed the email has said, and goes on being told, until it opens this link itself (report_public_report_kept)
    phone_says = case when instant_at is not null then jsonb_build_object('address', address, 'timing', timing, 'own_home', own_home, 'own_away', own_away, 'call_asked_at', call_asked_at) end,
    tell_tim = l.id is not null and l.status <> 'open' where id = s.id;   -- 110: Tim has closed this lead, and it stays closed: he is emailed once (report_public_notice)
  if l.id is null then return 'done'; end if;
  if onlead then
    perform public.lead_method(c.id, 'email', em, null, 'given', null, null);
    ml := case when s.instant_at is not null then 'Confirmed their email: ' else 'Asked for the full report by email and opened it: ' end || em || '.';   -- 110
    if other is not null then
      words := case when osame then 'Same name and the same email as ' || onm || ', already on record.' else 'Same email as ' || onm || ', already on record with a different name.' end || ' Check whether they are the same person.';
      if x.id is not null and (x.doubt is null or (osame and x.doubt_contact_id = other and x.doubt like 'Same name as %')) then   -- 110: the question already asked about them, now with the email too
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
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_report(p_token text, p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; v public.report_signups; w record; r jsonb; eid uuid; was text;   -- 078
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
  -- 110: another phone that gave a known email under the same name, and has opened its link since: the same person, so it has their report
  if public.report_joined(s) then
    perform public.report_repeat_join(s.id);
    r := public.report_public_report(public.report_mail_code(s), p_net);
    if r->>'ok' = 'true' and exists (select 1 from public.report_texts x where x.signup_id = s.id) then r := r || jsonb_build_object('texts', public.report_texts_state(s.id)); end if;   -- its own number, which could not be made one with theirs
    return r;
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
  elsif s.lead_id is null and s.dismissed_at is null and s.repeat_of is null then update public.report_signups set dismissed_at = now() where id = s.id;
  end if;
  update public.report_signups set opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  v := public.report_seen(p_token, s);   -- 110: the row as this code may see it
  select * into w from public.report_window();
  perform public.report_cache_fresh();
  -- 078: behind the wall the rows are never even read; what goes is what anyone is told on the public page
  if public.report_signup_wall(s) then
    return jsonb_build_object('ok', true, 'limited', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on) || public.report_texts_page(s);
  end if;
  select c.rows into r from public.report_cache c where c.id = 1;
  return jsonb_build_object('ok', true, 'first_name', public.report_greet(p_token, s), 'from', w.from_on, 'to', w.to_on, 'rows', coalesce(r, '[]'::jsonb), 'groups', public.report_groups(),
    'look', public.report_look(), 'consent_ask', public.report_consent_ask(),
    'more', jsonb_build_object('address', v.address <> '', 'timing', v.timing, 'call', public.report_call_now(v), 'consent', v.consent, 'wants', v.wants_update, 'off', v.lead_id is null and v.repeat_of is null, 'email', public.report_signup_email(v) is not null),   -- 071: a comma, not the end
    'texts', public.report_texts_shown(p_token, s))
    || case when s.tell_tim then jsonb_build_object('notice', true) else '{}'::jsonb end   -- 110: for the door (report_public_notice), which takes it out
    -- 110: the phone that typed the email: where its link went, and whether it failed to go. The same for a known email as for a new one, and the same once the link has been opened somewhere else (it is not told)
    || case when public.report_phone_only(p_token, s) then jsonb_build_object('mail', jsonb_build_object('to', s.email_ask, 'failed', s.send_error is not null)) else '{}'::jsonb end;   -- 071: the card "Know the moment a home sells near you"
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_report_kept(p_token text, p_net text, p_kept text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare j jsonb := public.report_public_report(p_token, p_net); h text := public.report_token_hash(p_token); hk text := public.report_token_hash(p_kept);
  x public.report_signups; y public.report_signups; other boolean;   -- 110: x, this phone's own; y, the one whose emailed link was opened
begin
  if j->>'ok' is distinct from 'true' then return j; end if;
  select * into y from public.report_signups where email_token_hash = h or (token_hash = h and email_token_hash is null and email is not null);
  select * into x from public.report_signups where token_hash = hk;
  if x.id is null or y.id is null then return j; end if;
  if x.id = y.id then
    -- 110: the phone that typed the email has opened its link: the same person, so its own code sees everything from now on
    update public.report_signups set phone_says = null where id = x.id and phone_says is not null;
    update public.report_texts set by_mail = false where signup_id = x.id and by_mail;
    if x.texts_row is not null then   -- its own number, if it gave one meanwhile (report_texts_apart), is theirs too: on the sign-up when that has none, else beside it
      update public.report_signups set email_proven_at = now() where id = x.texts_row and email_proven_at is null; perform public.report_repeat_join(x.texts_row);
    end if;
    return j || jsonb_build_object('mine', true, 'texts', public.report_texts_shown(p_kept, public.report_by_token(p_kept)));
  elsif x.repeat_of = y.id then
    -- 110: another phone that gave this email (report_repeat_join, until it is done). Under another name it goes on with its own report; on a lead
    -- Tim has closed he is told of the one who opened the link (report_public_notice)
    other := public.report_other(x);
    if x.email_proven_at is null then
      update public.report_signups set email_proven_at = now(), tell_tim = other and exists (select 1 from public.leads l where l.id = y.lead_id and l.status <> 'open') where id = x.id returning * into x;
      if x.tell_tim then update public.report_signups set tell_tim = false where id = y.id and email_proven_at = now(); end if;
    end if;
    perform public.report_repeat_join(x.id);
    return public.report_public_report(p_kept, p_net) || case when other or exists (select 1 from public.report_signups z where z.id = x.id and (z.more_at is not null or exists (select 1 from public.report_texts t where t.signup_id = z.id))) then jsonb_build_object('mine', true) else '{}'::jsonb end;
  elsif x.instant_at is not null and x.repeat_of is null and x.email_proven_at is null and x.email_ask = public.report_signup_email(y) then
    -- 110: this phone's own, newer sign-up gave the same email (Tim had closed the older one's lead): this link proves it for that one too
    if public.report_email_proven(x.id, x.email_token_hash) = 'done' then
      update public.report_signups set phone_says = null where id = x.id;
      return public.report_public_report(p_kept, p_net) || jsonb_build_object('mine', true) || case when j ? 'notice' then jsonb_build_object('notice', true) else '{}'::jsonb end;
    end if;
  end if;
  return j;
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_text_open(p_code text, p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); g public.text_log; r public.report_texts; s public.report_signups; rows_ jsonb; home jsonb; others jsonb := '[]'::jsonb; vw text := 'on'; wall boolean; tk text;   -- 110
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
      select * into r from public.report_texts where id = r.id; select * into s from public.report_signups where id = r.signup_id;   -- 110: the request may have joined another sign-up (report_repeat_join)
      if r.proven_at is null then perform public.report_text_proven(r.id); end if;
      if s.opened_at is null then perform public.report_signup_join(s.id); end if;
      exit;
    exception when lock_not_available then
      if i = 8 then
        -- still busy: their number's proof is kept (the daily run writes it onto Tim's records later). Someone already on record goes on to
        -- their page; someone new is told "busy" with nothing made yet, so their next tap makes it
        if not public.report_text_checked(g.id, r.id) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
        select * into s from public.report_signups where id = (select x.signup_id from public.report_texts x where x.id = r.id);   -- 110
        if s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
        exit;
      end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  select * into s from public.report_signups where id = (select x.signup_id from public.report_texts x where x.id = r.id);   -- 110
  if exists (select 1 from public.report_signups x where x.texts_row = s.id) then select * into s from public.report_signups where id = s.repeat_of; end if;   -- 110: that phone's own number (report_texts_apart): its own report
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
    update public.report_signups set dismissed_at = case when opened_at is not null and lead_id is null and repeat_of is null then coalesce(dismissed_at, now()) else dismissed_at end,
      opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  end if;
  -- 110: a number given through the emailed link opens with that link's code, never the phone's that typed the email
  tk := case when r.by_mail then public.report_mail_code(s) else public.report_token(s.id) end;
  return jsonb_build_object('ok', true, 'token', tk, 'suburb', g.lands,   -- 077: the suburb the text was about, for the page to open on
    'view', vw, 'open', not wall, 'first_name', public.report_greet(tk, s), 'home', home, 'others', others, 'gone', g.purpose = 'report_sold' and home is null) || public.report_texts_page(public.report_seen(tk, s)) || jsonb_build_object('texts', public.report_texts_shown(tk, s));   -- 110: only what that code may see
end $function$;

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
  keep_old := not r.by_mail and s.mobile is not null and s.mobile_norm is distinct from mn
    and not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false);
  if s.lead_id is not null and s.contact_id is not null then
    select * into l from public.leads where id = s.lead_id for no key update nowait;
    select * into c from public.crm_contacts where id = s.contact_id for no key update nowait;
    perform 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id for no key update nowait;
    isnew := c.id is not null and c.archived_at is null and c.created_at >= s.created_at
      and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.contact_id = c.id and x.matched_by = 'new');
    -- 110: a number the phone typed, while that phone has not opened its emailed link, goes on nobody but the person its own sign-up made
    if isnew and not r.by_mail and s.way_in = 'report' and s.instant_at is not null and (s.email_proven_at is null or s.phone_says is not null) and not public.report_signup_own(s, c.id) then isnew := false; end if;
    if isnew then
      perform public.lead_method(c.id, 'phone', r.mobile, null, 'given', null, null);   -- a NZ mobile is kept as a mobile (lead_method)
      if not exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.doubt is not null) then
        select x.contact_id, x.words into dc, dbt from public.lead_possible_same(c.id) x;
        if dc is not null then
          update public.person_links set doubt = dbt, doubt_contact_id = dc, updated_at = now() where source = 'lead' and source_id = s.lead_id and contact_id = c.id;
        end if;
      end if;
    elsif l.id is not null and not exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm = mn) then
      ml := 'Gave and checked the mobile ' || r.mobile || ' by text' || case when s.phone_says is not null and not r.by_mail then ' (from the phone that signed up)' else '' end || '.';   -- 110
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
  if s.repeat_of is not null then perform public.report_known_note(s, 'gave the mobile ' || r.mobile || ', checked by text.'); end if;   -- 110: a repeat: for Tim only
  -- (third review) with no lead or person to keep it, the old form's different mobile stays on the sign-up (never lost)
  if not keep_old and not r.by_mail then   -- 110: the sign-up's own mobile is the phone's
    begin   -- 078: with no email, one sign-up a number: when another holds this number, this one keeps the number it had (the request has the new one)
      update public.report_signups set mobile = r.mobile, mobile_norm = mn where id = s.id;
    exception when unique_violation then null;
    end;
  end if;
  update public.report_texts set proven_at = now() where id = r.id;
  return true;
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_text_email(p_token text, p_net text, p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.report_signups; em text := lower(btrim(coalesce(p_email, ''))); n text := public.offer_net(p_net);
begin
  -- 110: the email's lock, then the sign-up: the first open of an emailed link has the lock when it comes to this row (report_public_report_kept)
  if public.report_email_ok(em) then perform pg_advisory_xact_lock(hashtext('report-signup:' || em)); end if;
  s := public.report_by_token(p_token); select * into s from public.report_signups where id = s.id for no key update;   -- 110
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  -- 110: also "Send it again". Whoever has shown the email is theirs has nothing to send; the phone that only typed it is never told so
  if not public.report_signup_wall(s) and not public.report_phone_only(p_token, s) then return jsonb_build_object('ok', true, 'open', true, 'send', false, 'phone', p_token); end if;
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;
  -- 110: an open report keeps its email: another is the form again (report_public_signup, with its limits), whatever is so of either. Sending again
  -- counts as filling in the form, so one network never gets more emails out of us than the form allows
  if s.instant_at is not null then
    if em is distinct from s.email_ask then return jsonb_build_object('ok', false, 'reason', 'other_email'); end if;
    if public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 10 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  end if;
  if public.offer_hit_count('report_send', 'sig:' || s.id::text, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_emails'); end if;
  perform public.report_hit('report_send', 'sig:' || s.id::text);
  if s.instant_at is not null then perform public.report_hit('report_signup', n); end if;   -- 110: and the email's lock is taken first, above
  update public.report_signups set email_ask = em, email_token_hash = public.report_token_hash(public.report_email_token(id, em)), email_asked_at = now(), instant_at = coalesce(instant_at, now()), send_error = null
   where id = s.id returning * into s;   -- 110: the report opens now
  return public.report_link_send(s) || jsonb_build_object('now', true);   -- 110: now: the report is open to this phone
end $function$;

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
end $function$;

CREATE OR REPLACE FUNCTION public.agent_report_follow()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'lead_id', s.lead_id, 'first_name', s.first_name, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())),
      'looked_at', to_jsonb(s.suburbs_viewed), 'open_count', s.open_count,
      'email_typed', public.report_email_typed(s))   -- 110: typed, not confirmed yet
      order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id is not null);
end $function$;

CREATE OR REPLACE FUNCTION public.agent_report_moves()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('from', m.fr, 'to', m.tt, 'n', m.n, 'who', m.who) order by m.n desc, m.fr, m.tt), '[]'::jsonb)
    from (with q as materialized (   -- (third review) Lives in once per sign-up, the library read once
            select coalesce(nullif(public.report_lives_in(s, (select public.report_suburb_lib()))->>'suburb', ''), 'Unknown') fr, s.suburbs_viewed sv, s.lead_id,
                   s.first_name || ' ' || s.last_name nm
              from public.report_signups s where s.opened_at is not null and s.repeat_of is null and s.created_at >= now() - interval '90 days' and cardinality(s.suburbs_viewed) > 0)
          select p.fr, p.tt, count(*) n, jsonb_agg(jsonb_build_object('lead_id', p.lead_id, 'name', p.nm) order by p.nm) who
            from (select q.fr, v.tt, q.lead_id, q.nm from q cross join lateral unnest(q.sv) as v(tt)) p
           group by p.fr, p.tt order by count(*) desc, p.fr, p.tt limit 30) m);
end $function$;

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
  -- 110: what the phone that only typed the email knows of its suburbs: as it last had them, until it changes them itself or opens the link
  if not newnum and mail_ and o.phone_says is not null and not r.by_mail and not o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says || jsonb_build_object('tx_suburbs', to_jsonb(was)) where id = o.id;
  elsif not mail_ and o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says - 'tx_suburbs' where id = o.id; end if;
  if first_ and quiet then perform public.report_text_unsent(r.id, e164, 'report_first');   -- 110
  elsif first_ then
    -- 077: the first text only confirms the sign-up (no sale and no price); its link proves the number and opens their first suburb
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_confirm(ents, public.report_text_link(code)), 'report_first', code, null);
    update public.text_log set lands = ent where id = (snd->>'log_id')::uuid;
  end if;
  select * into o from public.report_signups where id = o.id;   -- 110: as it is now
  return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, o), 'send', snd, 'already_texted', again and r.status = 'waiting');   -- 078
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_more(p_token text, p_net text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; l public.leads; a text; tm text; pid uuid; made boolean; isfile boolean; callnew boolean := false;
  t public.crm_tasks; lines text := ''; prof uuid; profwho uuid; c public.crm_contacts; why text; onlead boolean; note text; mo boolean; mb boolean;
  stepok boolean := false; k public.crm_contacts; hops int := 0; onrec boolean; ask text; tf text;
  ow text; aw text;   -- 079
  po boolean; v public.report_signups; sig text;   -- 110: asked by the phone that typed the email and has not opened its link; the row as this code may see it; whose 20 an hour
  pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if public.report_joined(s) then return public.report_public_more(public.report_mail_code(s), p_net, p); end if;   -- 110: another phone of theirs that has opened the emailed link since
  if s.id is null or s.opened_at is null or (s.lead_id is null and s.repeat_of is null) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  sig := 'sig:' || s.id::text || case when s.token_hash <> public.report_token_hash(p_token) then ':mail' else '' end;   -- 110: each code its own, so neither hears of the other's
  if public.offer_hit_count('report_more', sig, null, interval '1 hour') >= 20 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_more', sig);
  select * into s from public.report_signups where id = s.id for update;
  po := public.report_phone_only(p_token, s); v := public.report_seen(p_token, s);   -- 110
  -- their answers are checked first (nothing is locked or changed for an answer that can't be taken)
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  -- 079: do they own a home (here, in the suburb the page asked about; elsewhere in Dunedin; no), and one somewhere else (yes, no)
  ow := nullif(coalesce(p->>'own', ''), ''); aw := nullif(coalesce(p->>'away', ''), '');
  if ow not in ('here', 'elsewhere', 'no') or aw not in ('yes', 'no') then raise exception 'Please choose one'; end if;
  if ow = 'here' then
    -- the suburb's name is the Sales library's own (the report's list, or one of the suburbs they chose from it), never what was sent: any other
    -- name, or none, is kept as Dunedin. The list is read as it stands, never made afresh here (a sign-up's row is held)
    ow := 'in ' || coalesce((select e from unnest(public.report_text_entries((select x.rows from public.report_cache x where x.id = 1))
        || coalesce((select x.suburbs from public.report_texts x where x.signup_id = s.id and x.kind = 'sold'), '{}')) e where e = p->>'own_in' limit 1), 'Dunedin');
  end if;
  -- 110: a repeat (a phone that typed an email a sign-up with an open lead already has): what it gives is kept on its own row, for its own page and
  -- for Tim to see on the known lead, with one line in that lead's notes, under its own name. A call is a step due now there, and his email. Nothing else
  -- of that person's changes, and nothing here waits for Tim or says "busy", which would hint that the email is known (report_known_note, _step)
  if s.repeat_of is not null then
    if a <> '' and lower(a) <> lower(s.address) then lines := lines || ', gave the address ' || a; end if;
    if tm is distinct from s.timing and tm is not null then lines := lines || ', is thinking of moving ' || case tm when 'soon' then 'in the next 6 months' when 'year' then 'in 6 to 12 months' else '(just keeping an eye on things)' end; end if;
    if ow is distinct from s.own_home and ow is not null then lines := lines || case ow when 'elsewhere' then ', owns a home elsewhere in Dunedin' when 'no' then ', doesn''t own a home in Dunedin' else ', owns a home ' || ow end; end if;
    if aw is distinct from s.own_away and aw is not null then lines := lines || case aw when 'yes' then ', owns a home outside Dunedin' else ', doesn''t own a home outside Dunedin' end; end if;
    if coalesce(p->>'call', '') = 'true' and not public.report_call_now(s) then callnew := true; lines := lines || ', asked Tim to call them'; end if;
    update public.report_signups set address = case when a <> '' then a else address end, timing = coalesce(tm, timing), own_home = coalesce(ow, own_home), own_away = coalesce(aw, own_away),
      call_asked_at = case when callnew then now() else call_asked_at end, call_mailed_at = case when callnew then null else call_mailed_at end, call_mail_error = case when callnew then null else call_mail_error end,
      more_at = now() where id = s.id returning * into s;
    if coalesce(p->>'consent', '') = 'true' and not s.consent and s.email_proven_at is not null then   -- someone else with that email, who has shown it is theirs: Tim adds them himself
      update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
      lines := lines || ', said yes to your monthly market update';
    end if;
    if lines <> '' then perform public.report_known_note(s, substr(lines, 3) || '.'); end if;
    if callnew then why := public.report_known_step(s); end if;
    return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_now(s), 'consent', s.consent, 'wants', s.wants_update,
        'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away))
      || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', (select x.lead_id from public.report_signups x where x.id = s.repeat_of),
           'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
           'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', null, 'email_typed', s.email_ask, 'repeat', why, 'confirmed', s.email_proven_at is not null, 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
             'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update, 'step', why = 'step', 'connected', false)) else '{}'::jsonb end;
  end if;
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
  if po and s.way_in = 'report' and c.id is not null and not public.report_signup_own(s, c.id) then c := null; end if;   -- 110: once Tim has joined anyone else's record with theirs, what the phone types changes no person
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  -- the market update: their own yes, with the button on their report (this door is reached only with their emailed link)
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null and not po then   -- 110: nor from a phone that never opened its link. 078: the update is an email, so never without one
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
  -- 079: their two answers, each kept in place of the last, with one plain line when it is new or has changed. Nothing else on the lead
  -- changes because of them, whichever they are: not its kind, its status, its step or its order
  if ow is distinct from s.own_home and ow is not null then
    update public.report_signups set own_home = ow where id = s.id returning * into s;
    lines := lines || case ow when 'elsewhere' then ' Owns a home elsewhere in Dunedin.' when 'no' then ' Doesn''t own a home in Dunedin.' else ' Owns a home ' || ow || '.' end;
  end if;
  if aw is distinct from s.own_away and aw is not null then
    update public.report_signups set own_away = aw where id = s.id returning * into s;
    lines := lines || case aw when 'yes' then ' Owns a home outside Dunedin.' else ' Doesn''t own a home outside Dunedin.' end;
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
    if not public.report_call_open(v) then   -- 110: v: an ask through the emailed link is not one the phone was told of, so its own still reaches Tim. 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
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
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || case when po and s.phone_says is not null then ' (from the phone that signed up)' else '' end || ':' || lines), 4000) where id = l.id;   -- 110: said once the email is confirmed on another device
  end if;
  update public.report_signups set more_at = now(), phone_says = case when po and phone_says is not null   -- 110: what the phone has said since
      then phone_says || jsonb_strip_nulls(jsonb_build_object('address', nullif(a, ''), 'timing', tm, 'own_home', ow, 'own_away', aw, 'call_asked_at', case when p->>'call' = 'true' then now() end)) else phone_says end where id = s.id returning * into s;
  v := public.report_seen(p_token, s);   -- 110
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', v.address <> '', 'timing', v.timing, 'call', public.report_call_open(v),   -- 078
      'consent', v.consent, 'wants', v.wants_update,
      'own', case when v.own_home like 'in %' then 'here' else v.own_home end, 'away', v.own_away))   -- 079: which are answered, never the suburb
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', public.report_signup_email(s), 'email_typed', case when s.instant_at is not null and s.email_proven_at is null then s.email_ask end, 'phone', po and s.phone_says is not null, 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update,
           'step', stepok, 'connected', l.connected_at is not null)) else '{}'::jsonb end;   -- (fourth review) so Tim's email says what happened
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_mailed(p_id uuid, p_kind text, p_error text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_kind = 'link' then
    update public.report_signups set sent_count = sent_count + case when p_error is null then 1 else 0 end, last_sent_at = case when p_error is null then now() else last_sent_at end,
      send_error = left(p_error, 300) where id = p_id;
  elsif p_kind = 'call' then
    update public.report_signups set call_mailed_at = case when p_error is null then now() else call_mailed_at end, call_mail_error = left(p_error, 300) where id = p_id;
    -- 110: a repeat's step, when Tim had that lead just as they asked
    perform public.report_known_step(x) from public.report_signups x where x.id = p_id and x.repeat_of is not null and not public.report_joined(x) and public.report_call_now(x);
  elsif p_kind = 'closed' then   -- 110: Tim knows (report_public_notice). When the email didn't go, the next opening tries again
    update public.report_signups set tell_tim = false where id = p_id and p_error is null;
  end if;
end $function$;

-- 110: someone confirmed their email on a lead Tim had already closed. The lead stays closed; the door emails him, once for each sign-up. (A lead
-- he has opened again by itself has nothing to tell: it is on his list)
create or replace function public.report_public_notice(p_token text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare s public.report_signups := public.report_by_token(p_token);
begin
  if s.id is null then return '[]'::jsonb; end if;
  update public.report_signups x set tell_tim = false from public.report_signups k join public.leads l on l.id = k.lead_id where x.tell_tim and k.id = coalesce(x.repeat_of, x.id) and l.status = 'open' and public.report_signup_email(x) = public.report_signup_email(s);
  -- lead_name: when who confirmed it is not who that lead is for
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.first_name || ' ' || x.last_name, 'lead_name', case when x.repeat_of is not null then k.first_name || ' ' || k.last_name end, 'email', public.report_signup_email(x), 'lead_id', k.lead_id, 'tim_email', (select nullif(p.email, '') from public.site_profile p where p.id)) order by x.created_at), '[]'::jsonb)
    from public.report_signups x join public.report_signups k on k.id = coalesce(x.repeat_of, x.id) where x.tell_tim and public.report_signup_email(x) = public.report_signup_email(s));
end $$;

-- 4. a reader of Tim's emails: the report as it is, with no sign-up. Nothing is kept about them but the count for the limits
create or replace function public.report_public_open_from(p_net text, p_tag text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare n text := public.offer_net(p_net); j jsonb := public.report_public_open(p_net); r jsonb;
begin
  -- over the limit (an office, or a robot): the same page as everyone else, with the form
  if j->>'ok' is distinct from 'true' or not public.report_tag_reader(p_tag) or public.offer_hit_count('report_reader', n, null, interval '1 hour') >= 240 then return j; end if;
  perform public.report_hit('report_reader', n);
  select c.rows into r from public.report_cache c where c.id = 1;
  return j || jsonb_build_object('reader', true, 'rows', coalesce(r, '[]'::jsonb));
end $$;
create or replace function public.report_public_photos_from(p_net text, p_tag text, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare n text := public.offer_net(p_net); w record; r jsonb;
begin
  if not public.report_tag_reader(p_tag) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if public.offer_hit_count('report_reader_photos', n, null, interval '1 hour') >= 600 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  if coalesce(cardinality(p_ids), 0) > 24 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  perform public.report_hit('report_reader_photos', n);
  -- as report_public_photos: only the homes in the report
  select * into w from public.report_window();
  select coalesce(jsonb_object_agg(x.id, (select coalesce(jsonb_agg(e->>'path' order by (e->>'position')::int nulls last, o), '[]'::jsonb)
           from jsonb_array_elements(x.photos) with ordinality as q(e, o) where coalesce(e->>'path', '') ~ '^sales/[A-Za-z0-9/._-]{1,250}$' and e->>'path' !~ '\.\.')), '{}'::jsonb)
    into r from public.sales_library_read('prospects', coalesce(p_ids, '{}')) x
   where x.sold_on >= w.from_on and x.sold_on <= w.to_on and x.home and x.counts and not x.left_out and x.price > 0;
  return jsonb_build_object('ok', true, 'photos', r);
end $$;

-- 5. who may call the new ones (the changed ones keep theirs)
revoke all on function public.report_tag_reader(text), public.report_signup_known(text), public.report_mail_code(public.report_signups), public.report_phone_only(text, public.report_signups),
  public.report_seen(text, public.report_signups), public.report_texts_hidden(text, public.report_signups, boolean), public.report_texts_row(text, public.report_signups, boolean), public.report_texts_rows(text, public.report_signups),
  public.report_net_full(text, text), public.report_net_text(public.report_signups, text, text), public.report_text_quiet(text), public.report_text_unsent(uuid, text, text), public.report_call_now(public.report_signups), public.report_email_typed(public.report_signups),
  public.report_signup_own(public.report_signups, uuid), public.report_name_key(public.report_signups), public.report_other(public.report_signups), public.report_joined(public.report_signups),
  public.report_greet(text, public.report_signups), public.report_link_send(public.report_signups), public.report_lead_line(uuid, text), public.report_known_note(public.report_signups, text), public.report_phone_moved(text, public.report_signups),
  public.report_known_step(public.report_signups, boolean), public.report_texts_apart(uuid), public.report_repeat_join(uuid) from public, anon, authenticated, service_role;
revoke all on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]), public.report_public_notice(text) from public, anon, authenticated;
grant execute on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]), public.report_public_notice(text) to service_role;

-- 6. a person's page (105): their sign-ups, and now the other rows kept beside each one (the phone's second number, another phone, another name), after
-- it, as the lead shows them. Those rows have no person of their own (repeat_of), so 105's words alone would leave them off every page of Tim's
create or replace function public.agent_person_signups(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  return (with mine as (select s.id, s.lead_id from public.report_signups s where s.contact_id is not null and s.lead_id is not null and public.person_kept(s.contact_id) = p_contact)
    select coalesce(jsonb_agg(e || jsonb_build_object('lead_id', g.lead_id) order by k.id is null, e->>'created_at' desc, e->>'id'), '[]'::jsonb)
      from (select distinct lead_id from mine) g cross join lateral jsonb_array_elements(public.agent_report_signups(g.lead_id)) e left join mine k on k.id::text = e->>'id'
     where k.id is not null or exists (select 1 from public.report_signups r join mine m on m.id = r.repeat_of where r.id::text = e->>'id'));
end $$;
revoke all on function public.agent_person_signups(uuid) from public, anon;
grant execute on function public.agent_person_signups(uuid) to authenticated;
