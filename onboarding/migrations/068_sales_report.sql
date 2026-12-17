-- 068: the Dunedin Sales Report, walled, with its permalink (onboarding/SALES-REPORT-PLAN.md: Tim's answers of 17 December 2026 and
-- his build go-ahead). Written and tested on the local stand-in chain only; NOT applied. Additive: one new table, two
-- widened checks, new functions, and one function replaced from its live body with one line added (agent_leads, marked 068).
--
-- People with no account never reach a table or a database function: the sales-report edge function (fn/sales_report.ts) is the only
-- door, and the report_public_* functions below can be run by the service role only.
--
--   report_signups          one row per email that asked for the report: the name, email and mobile as typed, the optional "mainly",
--                           the market update tick (starts empty; its yes, date and the exact words shown are kept), where they came in
--                           (print or online, from a tag on the link), the network as a fingerprint only, when the link was sent and
--                           first opened, the person and lead it made or joined, the suburbs looked at, the optional answers (address,
--                           timing, "Ask Tim to call me") and the one email to Tim. The link's token is never stored: it is worked out
--                           from the row's id and the door's secret salt (offer_settings.net_salt, never readable by signed-in users),
--                           so the same link can be sent again, and only its SHA-256 is kept for looking it up.
--   offer_hits              (018) the public doors' rate-limit marks: its kind check gains the report_* kinds. Nothing else changes.
--   person_links            (028) matched_by gains 'mobile' (a sign-up joined to a known person by their mobile and a name that fits).
--
-- Records per sign-up, made at the FIRST open of the emailed link (that open proves the email):
--   * ONE person (crm_contacts): the person already on record with that email when the name fits (person_find, 028's rule: the same
--     email with a name that doesn't fit is kept apart and flagged "Same person?" for Tim); else the person on record with that mobile
--     when the name fits; else a new person, relationship lead, with a "Same person?" flag when someone on record shares the name or
--     the mobile (lead_possible_same, 061). The email and mobile are added as given (lead_method, 059). A yes to the market update
--     sets marketing_consent opted_in with its date; no tick changes nothing.
--   * ONE lead (leads), kind buyer with no place (a buyer-style lead: leads_check), came_from "Dunedin sales report, printed QR code" or
--     "..., online", with the person to connect with first (lead_people, person_links). A person with an open sales report lead keeps
--     that one. They stay a lead until Tim's own "I've connected" (lead_stamp_connected: a person already a contact is connected now).
--     Nothing goes to LockedOn or ActivePipe.
--   * Their address (optional): the lead becomes a seller lead at a place marked profile only (lead_property_for, 059), with them as
--     its owner from the lead; an address that is already a property file is never joined (it is kept in their words for Tim).
--   * "Ask Tim to call me": the lead's next step is due now (Needs you), and the door emails Tim once.
--
-- Rate limits and the bot guard (report_public_signup): a hidden field, a form stamp from "open" (signed with the salt) that must be at
-- least 3 seconds and at most a day old, 5 sign-ups a network in 10 minutes and 20 a day, 3 emails to one address a day, 300 a day
-- across the site; every field bounded. Opening the report: 120 a network an hour; photos 300 a network an hour; the optional steps
-- 20 a link an hour. A token that isn't live is counted per network (at most 30 an hour recorded) and never blocks a live one.

-- ═══════════════ the sign-ups ═══════════════
create table public.report_signups (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  first_name text not null check (first_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
  last_name text not null check (last_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
  email text not null check (length(email) <= 254 and email = lower(email) and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  mobile text not null check (length(mobile) between 9 and 20),
  mobile_norm text not null check (mobile_norm ~ '^02[0-9]{7,9}$'),
  mainly text check (mainly in ('buying', 'selling', 'curious')),
  consent boolean not null default false,
  consent_at timestamptz,
  consent_words text check (length(consent_words) <= 400),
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

-- ═══════════════ widened checks (nothing removed) ═══════════════
alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind = any (array['info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change',
  'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more']));
alter table public.person_links drop constraint person_links_matched_by_check;
alter table public.person_links add constraint person_links_matched_by_check check (matched_by = any (array['email', 'name', 'record', 'new', 'tim', 'mobile']));

-- ═══════════════ helpers (nobody may call them directly) ═══════════════
-- the words shown beside the market update tick: the page shows exactly these (it reads them from "open"), and a yes keeps them
create function public.report_consent_words() returns text language sql immutable set search_path = public as $$
  select 'Send me Tim''s monthly Dunedin market update by email. Unsubscribe any time.'::text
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

-- the person and the lead, made or joined at the first open of the link (see the head of this file)
create function public.report_signup_join(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; nm text; cid uuid; mb text; dbt text; dc uuid; lid uuid; cf text; sd text;
  dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select * into s from public.report_signups where id = p_id for update;
  if s.id is null then raise exception 'Not found'; end if;
  if s.lead_id is not null and s.contact_id is not null then return jsonb_build_object('contact_id', s.contact_id, 'lead_id', s.lead_id, 'again', true); end if;
  nm := btrim(s.first_name || ' ' || s.last_name);
  -- 1. the email (proven by this open): the registered matching (person_find): the same email and a name that fits is that person;
  --    the same email with a name that doesn't fit is a separate person, flagged for Tim; one email is matched at a time (its lock)
  perform pg_advisory_xact_lock(hashtext('lw0-person:' || s.email));
  perform pg_advisory_xact_lock(hashtext('report-mobile:' || s.mobile_norm));
  if not exists (select 1 from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where m.kind = 'email' and m.value_norm = s.email and c.archived_at is null) then
    -- 2. no one has the email: the person with the mobile, when the name fits (a mobile is not proven, so a name that doesn't fit is
    --    never joined: they are made new below and flagged "Same person?")
    select c.id into cid from public.crm_contacts c
     where c.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm)
       and public.person_name_fits(c.id, nm, true)
     order by c.created_at, c.id limit 1;
    if cid is not null then mb := 'mobile'; end if;
  end if;
  if cid is null then
    select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
  end if;
  if cid is null then raise exception 'No person'; end if;
  if mb = 'new' then
    update public.crm_contacts set relationship = 'lead', first_name = s.first_name, last_name = s.last_name where id = cid;
  end if;
  perform public.lead_method(cid, 'email', s.email, null, 'given', null, null);
  perform public.lead_method(cid, 'phone', s.mobile, null, 'given', null, null);
  -- a new person who may be someone already on record (the same name, or the same mobile with another name): the doubt waits for Tim
  if mb = 'new' and dbt is null then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;
  if s.consent then
    update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Dunedin sales report', consent_at = s.consent_at where id = cid;
  end if;
  -- the lead: their open sales report lead if they have one, else a new one
  select l.id into lid from public.leads l where l.contact_id = cid and l.status = 'open' and l.became_file_at is null and l.came_from like 'Dunedin sales report%'
   order by l.created_at desc limit 1;
  if lid is null then
    cf := 'Dunedin sales report, ' || case when s.via = 'print' then 'printed QR code' else 'online' end || case when s.tag <> '' then ' (' || s.tag || ')' else '' end;
    sd := 'Asked for the Dunedin sales report on ' || dt || '.' || case s.mainly when 'buying' then ' Mainly buying.' when 'selling' then ' Mainly selling.' when 'curious' then ' Just curious.' else '' end;
    insert into public.leads (kind, place, came_from, said, created_by) values ('buyer', '', left(cf, 200), left(sd, 4000), 'sales report') returning id into lid;
    update public.leads set contact_id = cid where id = lid;
    insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id)
    values (cid, 'lead', lid, null, null, mb, dbt, dc) on conflict (source, source_id) do nothing;
    perform public.lead_people_put(lid, cid, 'buyer', true);
    perform public.lead_stamp_connected(lid);
  end if;
  update public.report_signups set contact_id = cid, lead_id = lid where id = s.id;
  return jsonb_build_object('contact_id', cid, 'lead_id', lid, 'matched_by', mb, 'doubt', dbt is not null);
end $$;

-- ═══════════════ the door (service role only: the sales-report edge function) ═══════════════
-- open: the teaser for anyone. City figures, the suburbs and their sale counts, the areas joined as one, the look, the words beside
-- the tick and a form stamp. No address, price or photo of any sale.
create function public.report_public_open(p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); w record; r jsonb;
begin
  if public.offer_hit_count('report_info', n, null, interval '10 minutes') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_info', n);
  select * into w from public.report_window();
  with s as (select public.report_suburb(x.suburb) sb, x.price, x.days_to_sell, x.sold_on from public.sales_library_read('prospects') x
              where x.sold_on >= w.from_on and x.sold_on <= w.to_on and x.home and x.counts and not x.left_out and x.price > 0)
  select jsonb_build_object('homes', count(*), 'median', round(percentile_cont(0.5) within group (order by price))::int,
      'days', round(percentile_cont(0.5) within group (order by days_to_sell))::int, 'latest', max(sold_on),
      'suburbs', (select coalesce(jsonb_object_agg(q.sb, q.n), '{}'::jsonb) from (select sb, count(*) n from s group by sb) q))
    into r from s;
  return jsonb_build_object('ok', true, 'from', w.from_on, 'to', w.to_on) || r
    || jsonb_build_object('groups', public.report_groups(), 'look', public.report_look(), 'consent_words', public.report_consent_words(),
         'stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint));
end $$;

-- signup: checks and records the sign-up (pending until the link is opened) and hands the edge function the link to email. A repeat
-- with the same email is the same row: before the first open its details are the latest typed (a yes to the update is never taken
-- back by an empty box); after it, nothing changes. Either way the same link is sent again, within the limits.
-- Answers: {ok, send, id, token, first_name, email, contact (for the email's sign-off)} | {ok true, send false, reason already_sent | spam} | {ok false, reason busy_*}
create function public.report_public_signup(p jsonb, p_net text, p_spam boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); fn text; ln text; em text; mo text; mn text; ml text; vi text; tg text; yes boolean; age interval;
  s public.report_signups; nid uuid; mailn text;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  if public.offer_hit_count('report_signup', n, null, interval '10 minutes') + public.offer_hit_count('report_spam', n, null, interval '10 minutes') >= 5
     or public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 20 then
    return jsonb_build_object('ok', false, 'reason', 'busy_network');
  end if;
  if public.offer_hit_count('report_signup', null, null, interval '1 day') >= 300 then return jsonb_build_object('ok', false, 'reason', 'busy_site'); end if;
  -- the robot guard: the hidden field, or a form posted with no stamp, a forged one, under 3 seconds after it was given out, or a day
  -- later. The page is told it went (so a robot learns nothing); nothing is kept and nothing is sent.
  age := public.report_stamp_age(p->>'stamp');
  if coalesce(p_spam, false) or age is null or age < interval '3 seconds' or age > interval '1 day' then
    perform public.report_hit('report_spam', n);
    return jsonb_build_object('ok', true, 'send', false, 'reason', 'spam');
  end if;
  fn := btrim(regexp_replace(coalesce(p->>'first_name', ''), '\s+', ' ', 'g')); ln := btrim(regexp_replace(coalesce(p->>'last_name', ''), '\s+', ' ', 'g'));
  em := lower(btrim(coalesce(p->>'email', ''))); mo := btrim(coalesce(p->>'mobile', ''));
  if fn = '' or ln = '' then raise exception 'Please add your first and last name'; end if;
  if length(fn) > 60 or length(ln) > 60 or fn !~ '^[[:alpha:]][[:alpha:] .''-]*$' or ln !~ '^[[:alpha:]][[:alpha:] .''-]*$' then raise exception 'Please check your name: letters only'; end if;
  if length(em) > 254 or em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Please check your email address'; end if;
  mn := public.crm_norm_value('mobile', mo);
  if length(mo) > 20 or mn !~ '^02[0-9]{7,9}$' then raise exception 'Please check your mobile number (for example 021 123 4567)'; end if;
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := lower(coalesce(p->>'tag', '')); if tg !~ '^[a-z0-9-]{0,30}$' then tg := ''; end if;
  yes := coalesce(p->>'consent', '') = 'true';
  -- one email at a time
  perform pg_advisory_xact_lock(hashtext('report-signup:' || em));
  mailn := public.offer_net('mail:' || em);
  if public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3 then return jsonb_build_object('ok', true, 'send', false, 'reason', 'already_sent'); end if;
  select * into s from public.report_signups where email = em for update;
  if s.id is null then
    nid := gen_random_uuid();
    insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, mainly, consent, consent_at, consent_words, via, tag, net_hash)
    values (nid, public.report_token_hash(public.report_token(nid)), fn, ln, em, mo, mn, ml, yes, case when yes then now() end, case when yes then public.report_consent_words() end, vi, tg, n)
    returning * into s;
  elsif s.opened_at is null then
    update public.report_signups set first_name = fn, last_name = ln, mobile = mo, mobile_norm = mn, mainly = coalesce(ml, mainly), via = vi, tag = tg, net_hash = n,
      consent = consent or yes, consent_at = case when consent then consent_at when yes then now() end,
      consent_words = case when consent then consent_words when yes then public.report_consent_words() end
     where id = s.id returning * into s;
  else
    -- opened already: their records are made; only a yes to the update is added (with its date and words) on them
    if yes and not s.consent then
      update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
      if s.contact_id is not null then update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Dunedin sales report', consent_at = s.consent_at where id = s.contact_id; end if;
    end if;
  end if;
  perform public.report_hit('report_signup', n);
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

-- report: the whole report, with the person's own link. The first open proves the email and makes (or joins) the person and the lead.
create function public.report_public_report(p_token text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); s public.report_signups; w record;
begin
  if public.offer_hit_count('report_view', n, null, interval '1 hour') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
  if s.id is null then
    if public.offer_hit_count('report_bad', n, null, interval '1 hour') < 30 then perform public.report_hit('report_bad', n); end if;
    return jsonb_build_object('ok', false, 'reason', 'closed');
  end if;
  perform public.report_hit('report_view', n);
  if s.opened_at is null or s.lead_id is null then perform public.report_signup_join(s.id); end if;
  update public.report_signups set opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  select * into w from public.report_window();
  return jsonb_build_object('ok', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on, 'rows', public.report_rows(), 'groups', public.report_groups(),
    'look', public.report_look(), 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null));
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

-- more: the optional steps, onto the same person and lead. {address, timing, call}. A call request puts the lead's next step due now
-- (Needs you); the first one hands the edge function what Tim's email needs (call_new), and a repeat never emails him again.
create function public.report_public_more(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); s public.report_signups; l public.leads; a text; tm text; pid uuid; made boolean; isfile boolean; callnew boolean := false;
  t public.crm_tasks; lines text := ''; prof uuid;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null or s.lead_id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if public.offer_hit_count('report_more', 'sig:' || s.id::text, null, interval '1 hour') >= 20 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_more', 'sig:' || s.id::text);
  select * into s from public.report_signups where id = s.id for update;
  select * into l from public.leads where id = s.lead_id for update;
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  -- the address: given once. The lead becomes a seller lead at a place on Tim's leads (profile only), with them as its owner from the
  -- lead. An address that is a property file is never joined (it stays in their words for Tim).
  if a <> '' and s.address = '' then
    update public.report_signups set address = a where id = s.id;
    lines := lines || ' Their address: ' || a || '.';
    if l.id is not null and l.kind = 'buyer' and l.property_id is null and l.status = 'open' then
      select x.property_id, x.made into pid, made from public.lead_property_for(a) x;
      select not profile_only into isfile from public.properties where id = pid;
      if not coalesce(isfile, true) and not public.property_is_removed(pid) then
        update public.leads set kind = 'seller', property_id = pid, place = left(a, 300) where id = l.id;
        update public.person_links set property_id = pid, role = 'owner', updated_at = now() where source = 'lead' and source_id = l.id;
        update public.person_links set property_id = pid, updated_at = now() where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id);
        update public.lead_people set part = 'owner' where lead_id = l.id and contact_id = l.contact_id;
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
        values (l.contact_id, pid, 'owner', true, current_date, 'lead')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end,
          ended_on = case when x.source = 'lead' then null else x.ended_on end;
        update public.crm_tasks set property_id = pid where lead_id = l.id and done_at is null;
      else
        lines := lines || ' (That address is already a property file or in Removed, so this lead was not joined to it.)';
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
  -- timeframe, so a buyer's timing is in the lead's words only). Tim's own timeframe is never written over.
  select * into l from public.leads where id = l.id;
  if l.kind = 'seller' and s.timing is not null and l.contact_id is not null then
    select id into prof from public.crm_profiles where lead_id = l.id for update;
    if prof is null then
      insert into public.crm_profiles (contact_id, profile_type, source, property_id, lead_id, timeframe) values (l.contact_id, 'seller', 'sales_report', null, l.id,
        case s.timing when 'soon' then 'Next 6 months' when 'year' then '6 to 12 months' else 'Keeping an eye on things' end);
    else
      update public.crm_profiles set timeframe = case s.timing when 'soon' then 'Next 6 months' when 'year' then '6 to 12 months' else 'Keeping an eye on things' end
       where id = prof and profile_type = 'seller' and (timeframe is null or timeframe in ('Next 6 months', '6 to 12 months', 'Keeping an eye on things'));
    end if;
  end if;
  if coalesce(p->>'call', '') = 'true' then
    if s.call_asked_at is null then
      callnew := true;
      update public.report_signups set call_asked_at = now() where id = s.id;
      lines := lines || ' Asked Tim to call them.';
    end if;
    -- Needs you: the lead's next step due now (Tim's own step keeps its words and comes forward)
    select * into t from public.crm_tasks where lead_id = l.id and done_at is null for update;
    if t.id is null then
      insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call them: they asked from the sales report', now(), l.contact_id,
        (select property_id from public.leads where id = l.id), 'sales_report', l.id);
    elsif t.due_at is null or t.due_at > now() then
      update public.crm_tasks set due_at = now() where id = t.id;
    end if;
  end if;
  if lines <> '' then
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ':' || lines), 4000) where id = l.id;
  end if;
  update public.report_signups set more_at = now() where id = s.id returning * into s;
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null))
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', s.email, 'mobile', s.mobile, 'via', s.via, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent)) else '{}'::jsonb end;
end $$;

-- ═══════════════ Tim's side ═══════════════
-- the sign-ups behind a lead (the lead's page shows them: where they came in, the tick, the suburbs looked at, the optional answers)
create function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error) order by s.created_at), '[]'::jsonb)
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
  public.report_by_token(text), public.report_signup_join(uuid) from public, anon, authenticated;
revoke all on function public.report_public_open(text), public.report_public_signup(jsonb, text, boolean), public.report_public_mailed(uuid, text, text),
  public.report_public_report(text, text), public.report_public_photos(text, text, uuid[], text), public.report_public_more(text, text, jsonb) from public, anon, authenticated;
grant execute on function public.report_public_open(text), public.report_public_signup(jsonb, text, boolean), public.report_public_mailed(uuid, text, text),
  public.report_public_report(text, text), public.report_public_photos(text, text, uuid[], text), public.report_public_more(text, text, jsonb) to service_role;
revoke all on function public.agent_report_signups(uuid) from public, anon;
grant execute on function public.agent_report_signups(uuid) to authenticated;
