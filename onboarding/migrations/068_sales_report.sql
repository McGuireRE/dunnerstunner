-- 068: the Dunedin Sales Report, walled, with its permalink (onboarding/SALES-REPORT-PLAN.md: Tim's answers of 17 December 2026 and
-- his build go-ahead). Written and tested on the local stand-in chain only; NOT applied. Additive: two new tables (the sign-ups and
-- a one-row cache of the report's figures), one widened check, new functions, and one function replaced from its live body with one
-- line added (agent_leads, marked 068). Changed after the eight independent reviews of 17 and 18 December 2026.
--
-- People with no account never reach a table or a database function: the sales-report edge function (fn/sales_report.ts) is the only
-- door, and the report_public_* functions below can be run by the service role only.
--
--   report_signups          one row per email that asked for the report: the name, email and mobile as typed, the optional "mainly",
--                           the form's tick (wants_update: they would like the market update; never consent), the market update
--                           consent (given only with the button on their report: its yes, time and the exact words shown), where they
--                           came in (print or online, from a tag on the link), the network as a fingerprint only, when the link was
--                           sent and first opened, the person and lead it made or joined, the suburbs looked at, the optional answers
--                           (address, timing, "Ask Tim to call me") and the one email to Tim. The link's token is never stored: it is
--                           worked out from the row's id and the door's secret salt (offer_settings.net_salt, never readable by
--                           signed-in users), so the same link can be sent again, and only its SHA-256 is kept for looking it up.
--   report_cache            one row: the report's rows and the teaser's city figures, rebuilt from the Sales library at most every five
--                           minutes (and each new day), so an anonymous view never runs a whole library read of its own.
--   offer_hits              (018) the public doors' rate-limit marks: its kind check gains the report_* kinds (report_wide: a sign-up from
--                           an IPv6 /48). Nothing else changes.
--
-- Records per sign-up, made at the FIRST open of the emailed link (that open proves the email):
--   * ONE person (crm_contacts), joined ONLY by the proven email: the person already on record with that email when the name fits
--     (person_find, 028's rule: the same email with a name that doesn't fit is kept apart and flagged "Same person?" for Tim). Anyone
--     else is a new person, relationship lead, with the "Same person?" flag when someone on record shares the name or the mobile
--     (lead_possible_same, 061): a mobile or a name is typed, never proven, so it never joins anyone by itself, and nothing is written
--     to that other record (no email, owner link, want, consent or connected mark) until Tim's own "Same person" joins them. The email
--     is added to the person as given (lead_method, 059); the mobile too on a NEW person only. A person found by the proven email never
--     gets the typed mobile on their record: "Gave the mobile ... on the form." goes in the lead's own words instead (unless their record
--     already has that number).
--   * ONE lead (leads), kind buyer with no place (a buyer-style lead: leads_check), came_from "Dunedin sales report, printed QR code" or
--     "..., online", with the person to connect with first (lead_people, person_links). A person with an open sales report lead keeps
--     that one. They stay a lead until Tim's own "I've connected" (lead_stamp_connected: a person already a contact, found by the proven
--     email, is connected now). Nothing goes to LockedOn or ActivePipe. A lead made once is never made again: if it is gone at a later
--     open, the sign-up is marked dismissed.
--   * The market update: the form's tick is only "wanted" (it puts the question first on their report). The consent itself is their
--     own tap on "Yes, send me Tim's monthly Dunedin market update" on the report, sent with their link's token ("more"): kept with the
--     time and the exact words shown, and the sign-up's own person marked opted in: never the lead's person to connect with first, whom
--     Tim can change. The sign-up's own person is the one its proven email made or found (report_signups.contact_id) while that record
--     is not archived; once Tim's own "Same person" has joined it to another record, the record that join kept (its joined_to pointer,
--     followed at most 5 joins) while that record is on the lead and holds the proven email (the sign-up then points at it); never
--     anyone else on the lead who has the email (a shared household email). Never over an opt-out (the person's, or the email's on any
--     record), never onto an email that has bounced on any record or is no longer on their record, never onto a record that is not
--     active (do not contact, inactive, deceased, archived), and no one at all when that person is no longer one of the lead's people
--     or their record was joined or removed with no kept record found (a line in the lead's notes for Tim instead: "Check who is using
--     this email." when the record is not active or no longer has the email). Opening the report never changes consent.
--   * Their address (optional): the lead becomes a seller lead at a place marked profile only (lead_property_for, 059), with the
--     sign-up's own person as its owner from the lead, ONLY when that place is new and the lead is still as the report made it (open,
--     buyer-style with no property, not yet connected, that person still on it); the lead's place words are filled only when empty. An
--     address already on Tim's records (a lead's place, a property file or Removed), or given once the lead is connected, is never
--     joined: it is kept in their words for Tim (and a line in the notes when that person is off the lead, or their record was joined
--     or removed).
--   * Their timing (optional): always in the lead's words. On a seller lead (they gave their address) it is also the goal's want, which
--     the existing qa_from_profile trigger makes a timing answer for that want's person: so the want is written only for the sign-up's
--     own person, while they are on the lead and the lead is open, not a file and not yet connected, and a want already on the goal is
--     changed only when it is theirs (never the person Tim marks to connect with first). Tim's own timeframe is never written over: the
--     report changes the want's timeframe only when it is empty or is still the words the report itself last wrote (it marks them in the
--     want's criteria, which Tim's own want screen clears when he saves), so his words stay even when they match one of the report's.
--   * "Ask Tim to call me": the door emails Tim once; on an open lead that is not a file, its next step is due now (Needs you). The step
--     is Tim's task on the lead, so it names the lead's person to connect with first (not data about the sign-up's person). Tim's email
--     says whether a step was made and whether he has connected with them.
--
-- Rate limits and the bot guard (report_public_signup): a hidden field, a form stamp from "open" (signed with the salt) that must be at
-- least 3 seconds and at most a day old, 5 sign-ups a network in 10 minutes and 10 a day (the door gives an IPv6 caller's /64 as its
-- network), 20 a day from one IPv6 /48 whichever /64 in it (the door gives the /48 as p_wide; marks of kind report_wide), 3 emails to
-- one address a day, 100 a day across the site (the first refusal of a day hands the door Tim's email, so he hears once); every field
-- bounded, and the email one strict shape (the same on the page, the door and the table's check). Opening the report: 120 a network
-- an hour; photos 300 a network an hour; the optional steps 20 a link an hour. A token that isn't live is counted per network (at most
-- 30 an hour recorded) and never blocks a live one. Marks older than two days are pruned at each open and sign-up. A sign-up never
-- opened is deleted 30 days after its last email.

-- ═══════════════ the sign-ups ═══════════════
create table public.report_signups (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  first_name text not null check (first_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
  last_name text not null check (last_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
  -- one strict shape (the page, the door and report_public_signup use the same): no comma, semicolon, space, angle bracket, quote or
  -- bracket, so the one sender can never read it as more than one address
  email text not null check (length(email) <= 254 and email = lower(email) and email ~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$'),
  mobile text not null check (length(mobile) between 9 and 20),
  mobile_norm text not null check (mobile_norm ~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$'),   -- a NZ mobile, or + and a country code (shape only)
  mainly text check (mainly in ('buying', 'selling', 'curious')),
  wants_update boolean not null default false,   -- the form's tick: they would like the market update. NOT consent: it only puts the question first on their report
  consent boolean not null default false,        -- the market update yes, given only with the button on their report (reached through their own emailed link)
  consent_at timestamptz,
  consent_words text check (length(consent_words) <= 400),   -- the exact words shown with the button
  via text not null check (via in ('print', 'online')),
  tag text not null default '' check (tag ~ '^[a-z0-9-]{0,30}$'),
  net_hash text not null check (net_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sent_count int not null default 0,
  last_sent_at timestamptz,
  send_error text check (length(send_error) <= 300),
  opened_at timestamptz,
  last_opened_at timestamptz,
  open_count int not null default 0,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  lead_id uuid references public.leads(id) on delete set null,
  suburbs_viewed text[] not null default '{}' check (cardinality(suburbs_viewed) <= 40),
  address text not null default '' check (length(address) <= 300),
  timing text check (timing in ('soon', 'year', 'watching')),
  more_at timestamptz,
  call_asked_at timestamptz,
  call_mailed_at timestamptz,
  call_mail_error text check (length(call_mail_error) <= 300),
  dismissed_at timestamptz,      -- the lead it made is gone: never made again
  check (consent = (consent_at is not null) and consent = (consent_words is not null))
);
create unique index report_signups_email on public.report_signups (email);
create index report_signups_lead on public.report_signups (lead_id);
create index report_signups_contact on public.report_signups (contact_id);
create trigger touch_report_signups before update on public.report_signups for each row execute function public.touch_updated();
alter table public.report_signups enable row level security;
create policy report_signups_agent_read on public.report_signups for select to authenticated using (public.is_agent());
revoke all on public.report_signups from anon;
revoke insert, update, delete, truncate, trigger, references on public.report_signups from authenticated;

-- the report's rows and the teaser's figures, kept for at most five minutes (report_cache_fresh): one row, nobody reads it but the door's functions
create table public.report_cache (
  id int primary key default 1 check (id = 1),
  to_on date not null,
  built_at timestamptz not null default now(),
  teaser jsonb not null,
  rows jsonb not null
);
alter table public.report_cache enable row level security;
revoke all on public.report_cache from anon, authenticated;

-- ═══════════════ a widened check (nothing removed) ═══════════════
alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind = any (array['info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change',
  'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide']));

-- ═══════════════ helpers (nobody may call them directly) ═══════════════
-- the market update question on their report (reached only through their own emailed link): the button's words and the line under it,
-- exactly as the page shows them (it reads them from "report"); a yes keeps them as the consent's words (report_consent_words)
create function public.report_consent_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('button', 'Yes, send me Tim''s monthly Dunedin market update', 'note', 'By email, once a month. Unsubscribe any time.')
$$;
create function public.report_consent_words() returns text language sql immutable set search_path = public as $$
  select (a->>'button') || '. ' || (a->>'note') from (select public.report_consent_ask() a) x
$$;
-- a name as a phone types it: curly apostrophes (U+2019, U+2018, U+02BC) become ', other hyphens and the en dash (U+2010, U+2011,
-- U+2013) become -, a non-breaking space a space; spaces run together and trimmed. So O'Neill typed with a curly apostrophe, and
-- Smith-Jones typed with a non-breaking hyphen, are kept plain.
create function public.report_name_clean(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(translate(coalesce(t, ''), E'\u2019\u2018\u02BC\u2010\u2011\u2013\u00A0', repeat('''', 3) || '--- '), '\s+', ' ', 'g'))
$$;
-- one spelling per suburb: "St Clair", "St. Clair" and "Saint Clair" are all "Saint Clair"
create function public.report_suburb(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.ap_suburb_name(t), '^(st\.?|saint)\s+', 'Saint ', 'i')
$$;
-- the link's token, from the row's id and the door's salt (never stored), and the SHA-256 kept for looking it up
create function public.report_token(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  select rtrim(translate(encode(extensions.hmac(p_id::text || ':sales-report-link', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '+/', '-_'), '=')
$$;
create function public.report_token_hash(p_token text) returns text language sql immutable set search_path = public as $$
  select encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex')
$$;
-- the form stamp: when the form was given out, signed, so a robot can't post the form straight away without opening the page
create function public.report_stamp(p_ms bigint) returns text language sql stable security definer set search_path = public as $$
  select p_ms::text || '.' || left(encode(extensions.hmac(p_ms::text || ':sales-report-form', (select net_salt from public.offer_settings), 'sha256'), 'hex'), 32)
$$;
create function public.report_stamp_age(p_stamp text) returns interval language plpgsql stable security definer set search_path = public as $$
declare ms bigint;
begin
  if coalesce(p_stamp, '') !~ '^[0-9]{12,14}\.[0-9a-f]{32}$' then return null; end if;
  ms := split_part(p_stamp, '.', 1)::bigint;
  if public.report_stamp(ms) <> p_stamp then return null; end if;
  return clock_timestamp() - to_timestamp(ms / 1000.0);
end $$;
-- the window: the 12 months to today in New Zealand
create function public.report_window(out from_on date, out to_on date) language sql stable set search_path = public as $$
  select ((now() at time zone 'Pacific/Auckland')::date - interval '12 months')::date, (now() at time zone 'Pacific/Auckland')::date
$$;
-- the report's sales, read live from the Sales library (sales_library_read, corrections applied): homes only, counted, not left out
-- (farms are not homes since 064), in the window. Each row: [id, address, suburb (one spelling), date, price, bedrooms, floor m2,
-- land m2, days to sell, photos]. Newest first.
create function public.report_rows() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_array(s.id, s.address, public.report_suburb(s.suburb), s.sold_on, s.price, s.bedrooms, s.floor_m2, s.land_m2, s.days_to_sell,
      jsonb_array_length(coalesce(s.photos, '[]'::jsonb)))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb)
    from public.sales_library_read('prospects') s, public.report_window() w
   where s.sold_on >= w.from_on and s.sold_on <= w.to_on and s.home and s.counts and not s.left_out and s.price > 0
$$;
-- the cache of the report's rows and the teaser's city figures, made fresh when it is five minutes old or from another day (read again
-- with report_rows and kept). One rebuild at a time: while one is running, the others use the last one if it is for today. Callers then
-- read only the part they need (the teaser never reads the rows). teaser: {homes, median, days, latest, suburbs: {suburb: count}}.
create function public.report_cache_fresh() returns void language plpgsql security definer set search_path = public as $$
declare cid int; con date; cat timestamptz; w record; t jsonb; r jsonb;
begin
  select * into w from public.report_window();
  select c.id, c.to_on, c.built_at into cid, con, cat from public.report_cache c where c.id = 1;   -- never the rows themselves
  if cid is not null and con = w.to_on and cat > clock_timestamp() - interval '5 minutes' then return; end if;
  if not pg_try_advisory_xact_lock(hashtext('report-cache')) and cid is not null and con = w.to_on then return; end if;
  r := public.report_rows();
  select jsonb_build_object('homes', count(*), 'median', round(percentile_cont(0.5) within group (order by q.price))::int,
      'days', round(percentile_cont(0.5) within group (order by q.days))::int, 'latest', max(q.d),
      'suburbs', (select coalesce(jsonb_object_agg(z.sb, z.n), '{}'::jsonb) from (select e->>2 sb, count(*) n from jsonb_array_elements(r) e group by e->>2) z))
    into t from (select (e->>4)::numeric price, (e->>8)::numeric days, (e->>3)::date d from jsonb_array_elements(r) e) q;
  insert into public.report_cache (id, to_on, built_at, teaser, rows) values (1, w.to_on, clock_timestamp(), t, r)
  on conflict (id) do update set to_on = excluded.to_on, built_at = excluded.built_at, teaser = excluded.teaser, rows = excluded.rows;
end $$;
-- the areas that open as one (Tim's one-suburb groups, as the appraisal joins them): [{name, suburbs}]
create function public.report_groups() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', g.name, 'suburbs', (select coalesce(jsonb_agg(distinct public.report_suburb(x)), '[]'::jsonb) from unnest(g.suburbs) x where public.ap_suburb_name(x) <> ''))
      order by g.name collate "C", g.id), '[]'::jsonb)
    from public.suburb_groups g where g.mode = 'one_suburb'
$$;
-- what every visitor sees around the report: the header Tim chose for the Claude page (the Botanical gardens aerial clip from his
-- header library; his default clip if that one is gone), the review he chose (his default: the newest ticked five-star review if that
-- one is gone), and his public contact with his picture and About (site_profile_public: off means off; the pictures are in the public
-- site-public bucket)
create function public.report_look() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'header', (select jsonb_build_object('path', h.path, 'still', h.still_path, 'credit', h.credit, 'mime', h.mime_type) from public.header_clips h
                where h.archived_at is null order by (h.id = '7f3a5aac-d78e-4150-b36b-0b34b046f860'::uuid or h.title = 'Botanical gardens aerial') desc, h.is_default desc, h.sort_order, h.created_at limit 1),
    'review', (select jsonb_build_object('reviewer', r.reviewer, 'rating', r.rating, 'on', r.reviewed_on, 'body', r.body) from public.tim_reviews r
                where r.ticked and r.removed_at is null and r.rating = 5 order by (r.id = '6c0d5a35-0d60-43aa-8af9-dc35e2324651'::uuid) desc, r.reviewed_on desc, r.id limit 1),
    'contact', (select jsonb_build_object('name', p->>'name', 'licence', p->>'licence', 'phone', p->>'phone', 'email', p->>'email', 'photo_path', p->>'photo_path',
                  'about', jsonb_build_object('heading', left(coalesce(p->'about'->'tim'->>'heading', ''), 120), 'body', left(coalesce(p->'about'->'tim'->>'body', ''), 4000),
                    'image_path', p->'about'->'tim'->>'image_path')) from public.site_profile_public() p))
$$;
-- the network's limit, and a hit recorded
create function public.report_hit(p_kind text, p_net text) returns void language sql security definer set search_path = public as $$
  insert into public.offer_hits (kind, net) values (p_kind, p_net)
$$;
-- a live link: the sign-up with this token
create function public.report_by_token(p_token text) returns public.report_signups language sql stable security definer set search_path = public as $$
  select s.* from public.report_signups s where coalesce(p_token, '') ~ '^[A-Za-z0-9_-]{43}$' and s.token_hash = public.report_token_hash(p_token)
$$;

-- the person and the lead, made or joined at the first open of the link (see the head of this file). Joined to someone on record ONLY
-- by the proven email (person_find); a shared mobile or name makes a new person with the "Same person?" flag, and nothing is written to
-- the other record until Tim joins them.
create function public.report_signup_join(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; nm text; cid uuid; mb text; dbt text; dc uuid; lid uuid; cf text; sd text; ml text; cid2 uuid; mb2 text;
  dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select * into s from public.report_signups where id = p_id for update;
  if s.id is null then raise exception 'Not found'; end if;
  if s.lead_id is not null and s.contact_id is not null then return jsonb_build_object('contact_id', s.contact_id, 'lead_id', s.lead_id, 'again', true); end if;
  nm := btrim(s.first_name || ' ' || s.last_name);
  -- the email (proven by this open), by the registered matching (person_find, which takes the email's lock): the same email and a
  -- name that fits is that person; the same email with a name that doesn't fit is a separate person, flagged for Tim; no one with the
  -- email is a new person
  select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
  if cid is null then raise exception 'No person'; end if;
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
  perform public.lead_method(cid, 'email', s.email, null, 'given', null, null);
  -- the mobile is typed, never proven: it goes on a NEW person only. A person found by the proven email never gets it on their record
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
    cf := 'Dunedin sales report, ' || case when s.via = 'print' then 'printed QR code' else 'online' end || case when s.tag <> '' then ' (' || s.tag || ')' else '' end;
    sd := 'Asked for the Dunedin sales report on ' || dt || '.' || case s.mainly when 'buying' then ' Mainly buying.' when 'selling' then ' Mainly selling.' when 'curious' then ' Just curious.' else '' end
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
end $$;

-- ═══════════════ the door (service role only: the sales-report edge function) ═══════════════
-- open: the teaser for anyone. City figures, the suburbs and their sale counts (the cache's teaser only: never its rows), the areas
-- joined as one, the look and a form stamp. No address, price or photo of any sale. Old rate-limit marks are pruned here too.
create function public.report_public_open(p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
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
         'stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint));
end $$;

-- signup: checks and records the sign-up (pending until the link is opened) and hands the edge function the link to email. A repeat
-- with the same email is the same row, and only sends the same link again, within the limits: nothing on the row is ever written over
-- (whoever types an email can't change what its owner gave, and a tick typed into this anonymous form is never consent: the consent is
-- given only on the report itself, see report_public_more).
-- Answers: {ok, send, id, token, first_name, email, contact (for the email's sign-off)} | {ok true, send false, reason already_sent | spam}
--   | {ok false, reason busy_*} (busy_site with tell_tim and tim_email the first time in a day the site's cap is reached: the door emails Tim)
create function public.report_public_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb language plpgsql security definer set search_path = public as $$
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
  -- one strict shape, as the table's check, the door and the page ("a@b.co," or "a@b.co;x.y" would be more than one address to the sender)
  if length(em) > 254 or em !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$' then raise exception 'Please check your email address'; end if;
  mn := public.crm_norm_value('mobile', mo);
  -- a NZ mobile (02...), or one from overseas: + and the country code (+61 ..., +44 ...): its shape only
  if length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$' then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;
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

-- the edge function's record of each email it sent (or failed to send): the link to the person, or Tim's one call request email
create function public.report_public_mailed(p_id uuid, p_kind text, p_error text) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_kind = 'link' then
    update public.report_signups set sent_count = sent_count + case when p_error is null then 1 else 0 end, last_sent_at = case when p_error is null then now() else last_sent_at end,
      send_error = left(p_error, 300) where id = p_id;
  elsif p_kind = 'call' then
    update public.report_signups set call_mailed_at = case when p_error is null then now() else call_mailed_at end, call_mail_error = left(p_error, 300) where id = p_id;
  end if;
end $$;

-- report: the whole report, with the person's own link. The first open proves the email and makes (or joins, by that email only) the
-- person and the lead; a later open never makes them again (a lead that is gone marks the sign-up dismissed, and the optional steps are
-- off). Opening never changes consent: "more" carries the market update question (first when they ticked the form) and its words.
-- The rows come from the cache.
create function public.report_public_report(p_token text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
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
    'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null, 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null));
end $$;

-- photos: the stored photos of up to 24 of the report's sales (paths only: the edge function makes short-lived links), and the suburb
-- being looked at noted on the sign-up (for Tim's "Suburbs looked at")
create function public.report_public_photos(p_token text, p_net text, p_ids uuid[], p_suburb text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); s public.report_signups; w record; r jsonb; sb text := lower(coalesce(p_suburb, ''));
begin
  if public.offer_hit_count('report_photos', n, null, interval '1 hour') >= 300 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if coalesce(cardinality(p_ids), 0) > 24 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  perform public.report_hit('report_photos', n);
  if sb ~ '^[a-z0-9-]{1,60}$' and not (sb = any (s.suburbs_viewed)) and cardinality(s.suburbs_viewed) < 40 then
    update public.report_signups set suburbs_viewed = suburbs_viewed || sb where id = s.id;
  end if;
  select * into w from public.report_window();
  select coalesce(jsonb_object_agg(x.id, (select coalesce(jsonb_agg(e->>'path' order by (e->>'position')::int nulls last, o), '[]'::jsonb)
           from jsonb_array_elements(x.photos) with ordinality as q(e, o) where coalesce(e->>'path', '') ~ '^sales/[A-Za-z0-9/._-]{1,250}$' and e->>'path' !~ '\.\.')), '{}'::jsonb)
    into r from public.sales_library_read('prospects', coalesce(p_ids, '{}')) x
   where x.sold_on >= w.from_on and x.sold_on <= w.to_on and x.home and x.counts and not x.left_out and x.price > 0;
  return jsonb_build_object('ok', true, 'photos', r);
end $$;

-- more: the optional steps, onto the same person and lead, with the person's own link. {address, timing, call, consent}. The market
-- update yes ({consent: true}, from the button on their report) is kept on the sign-up with the time and the exact words shown, and the
-- sign-up's own person (never the lead's person to connect with first, whom Tim can change) is marked opted in: never over an opt-out
-- (the person's, or the email's on any record), never onto an email that has bounced on any record or is no longer on their record,
-- never onto anyone whose record is not active (do not contact, inactive, deceased, archived), and no one when that person is no
-- longer one of the lead's people or their record was joined or removed (a line in the lead's notes for Tim instead). The sign-up's own
-- person: report_signups.contact_id while that record is not archived; once Tim's own "Same person" has joined it to another record
-- (which archives it), the record that join kept (followed by its joined_to pointer, at most 5 joins) while it is on this lead and holds
-- the proven email, and the sign-up points at that record from then on. After the sign-up, every row of Tim's records it will change
-- is taken at once without waiting, or none is and it tries again shortly; still busy after 8 tries, it answers "busy" with none of
-- their answers kept (seventh review: see the block below). A call request puts an open lead's next step due now (Needs you); the
-- first one hands the edge function what Tim's email needs (call_new, with whether a step was made and whether Tim has connected), and
-- a repeat never emails him again.
create function public.report_public_more(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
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
     and exists (select 1 from public.crm_contact_methods m where m.contact_id = k.id and m.kind = 'email' and m.value_norm = s.email) then
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id returning * into s;
  end if;
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  -- the market update: their own yes, with the button on their report (this door is reached only with their emailed link)
  if coalesce(p->>'consent', '') = 'true' and not s.consent then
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
end $$;

-- ═══════════════ Tim's side ═══════════════
-- the sign-ups behind a lead (the lead's page shows them: where they came in, the tick, the suburbs looked at, the optional answers)
create function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id = p_lead);
end $$;

-- agent_leads (063, replaced from its live body; the one line marked 068 added): each lead's came_from, so the list can show where it came from
create or replace function public.agent_leads() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
      -- 061: the person's relationship (the Connected mark), the goal's people with their parts, and any "Same person?" waiting on them
      || jsonb_build_object('relationship', c.relationship, 'people', public.lead_people_json(l.id), 'doubts', public.lead_doubts_json(l.id))
      || jsonb_build_object('card_doc_id', public.lead_card_doc(l.id))   -- 063: the picture Tim picked for the card, while it is still one of the goal's pictures
      || jsonb_build_object('came_from', l.came_from)   -- 068: where the lead came from (the sales report's leads say so on the list)
      order by l.created_at desc), '[]'::jsonb)
    from public.leads l left join public.properties p on p.id = l.property_id left join public.crm_contacts c on c.id = l.contact_id);
end $$;

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_consent_words(), public.report_suburb(text), public.report_token(uuid), public.report_token_hash(text), public.report_stamp(bigint),
  public.report_stamp_age(text), public.report_window(), public.report_rows(), public.report_groups(), public.report_look(), public.report_hit(text, text),
  public.report_by_token(text), public.report_signup_join(uuid), public.report_name_clean(text), public.report_cache_fresh(),
  public.report_consent_ask() from public, anon, authenticated;
revoke all on function public.report_public_open(text), public.report_public_signup(jsonb, text, boolean, text), public.report_public_mailed(uuid, text, text),
  public.report_public_report(text, text), public.report_public_photos(text, text, uuid[], text), public.report_public_more(text, text, jsonb) from public, anon, authenticated;
grant execute on function public.report_public_open(text), public.report_public_signup(jsonb, text, boolean, text), public.report_public_mailed(uuid, text, text),
  public.report_public_report(text, text), public.report_public_photos(text, text, uuid[], text), public.report_public_more(text, text, jsonb) to service_role;
revoke all on function public.agent_report_signups(uuid) from public, anon;
grant execute on function public.agent_report_signups(uuid) to authenticated;
