-- Rollback test for migration 068 (the Dunedin Sales Report, walled, with its permalink). Run with onboarding/tests/sales-report-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all.
-- Nothing is kept: no table, column, check, function or row. Lower case reads as expected; CAPITALS mean something was wrong; the first
-- line counts them.
-- Written to run as the practice run on LIVE (whoever runs it there once Tim says so, not the builder) as well as on the local stand-in
-- (tests/sales-report-standin.sql says how it is built; local PostgreSQL only). It only reads what is already there (to show nothing
-- stored changes) and writes invented rows of its own inside the block (every name Rbtest-something, emails at example.com, suburbs
-- Rbvale, Rbhill, Rbdale and St or Saint Rbclair, mobiles 029 9999 99xx), all undone by the final raise. Nothing is emailed: the emails
-- are the edge function's, which this block never calls. It prints counts and true/false only: never a name, address, email or figure
-- from a real row.
do $t$
declare out text := ''; v_x text; j jsonb; j2 jsonb; ok boolean; v_n int; v_m int; td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; guard_before text; trg_before text; pol_before text; grants_before text; leads_before text; sales_before text; hits_before int;
  al_before text; contacts_before int;
  v_s1 uuid; v_s2 uuid; v_s3 uuid; v_s4 uuid; v_s5 uuid; v_s6 uuid; v_s7 uuid; v_s8 uuid; v_s9 uuid;
  v_c1 uuid; v_c2 uuid; v_c3 uuid; v_c4 uuid; v_c5 uuid; v_c6 uuid; v_c7 uuid; v_c8 uuid; v_cid uuid; tk8 text; tk9 text; v_lid uuid; v_pid uuid; v_fid uuid; v_tid uuid;
  tk1 text; tk2 text; tk3 text; tk4 text; tk5 text; tk6 text; tk7 text;
  v_c9 uuid; v_c10 uuid; tk10 text;   -- (third review)
  v_k uuid; v_c11 uuid;   -- (fourth review)
  v_c12 uuid; v_c13 uuid;   -- (fifth review)
  v_ks uuid[];   -- (sixth review)
  v_r record;   -- a sign-up row (its type is made by the migration inside this block)
  good text;   -- a form stamp ten seconds old
begin
  -- (fifth review) the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  -- ── before 068 ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_leads';
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into grants_before
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sales_before from public.market_sales q;
  select count(*) into contacts_before from public.crm_contacts;
  select md5(regexp_replace(prosrc, '\n[ \t]*--[^\n]*', '', 'g')) into al_before from pg_proc where oid = 'public.agent_leads()'::regprocedure;

  create table public.report_signups (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  first_name text not null check (first_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
  last_name text not null check (last_name ~ '^[[:alpha:]][[:alpha:] .''-]{0,59}$'),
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

create table public.report_cache (
  id int primary key default 1 check (id = 1),
  to_on date not null,
  built_at timestamptz not null default now(),
  teaser jsonb not null,
  rows jsonb not null
);
alter table public.report_cache enable row level security;
revoke all on public.report_cache from anon, authenticated;

alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind = any (array['info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change',
  'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide']));

create function public.report_consent_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('button', 'Yes, send me Tim''s monthly Dunedin market update', 'note', 'By email, once a month. Unsubscribe any time.')
$$;
create function public.report_consent_words() returns text language sql immutable set search_path = public as $$
  select (a->>'button') || '. ' || (a->>'note') from (select public.report_consent_ask() a) x
$$;
create function public.report_name_clean(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(translate(coalesce(t, ''), E'\u2019\u2018\u02BC\u2010\u2011\u2013\u00A0', repeat('''', 3) || '--- '), '\s+', ' ', 'g'))
$$;
create function public.report_suburb(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.ap_suburb_name(t), '^(st\.?|saint)\s+', 'Saint ', 'i')
$$;
create function public.report_token(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  select rtrim(translate(encode(extensions.hmac(p_id::text || ':sales-report-link', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '+/', '-_'), '=')
$$;
create function public.report_token_hash(p_token text) returns text language sql immutable set search_path = public as $$
  select encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex')
$$;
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
create function public.report_window(out from_on date, out to_on date) language sql stable set search_path = public as $$
  select ((now() at time zone 'Pacific/Auckland')::date - interval '12 months')::date, (now() at time zone 'Pacific/Auckland')::date
$$;
create function public.report_rows() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_array(s.id, s.address, public.report_suburb(s.suburb), s.sold_on, s.price, s.bedrooms, s.floor_m2, s.land_m2, s.days_to_sell,
      jsonb_array_length(coalesce(s.photos, '[]'::jsonb)))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb)
    from public.sales_library_read('prospects') s, public.report_window() w
   where s.sold_on >= w.from_on and s.sold_on <= w.to_on and s.home and s.counts and not s.left_out and s.price > 0
$$;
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
create function public.report_groups() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', g.name, 'suburbs', (select coalesce(jsonb_agg(distinct public.report_suburb(x)), '[]'::jsonb) from unnest(g.suburbs) x where public.ap_suburb_name(x) <> ''))
      order by g.name collate "C", g.id), '[]'::jsonb)
    from public.suburb_groups g where g.mode = 'one_suburb'
$$;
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
create function public.report_hit(p_kind text, p_net text) returns void language sql security definer set search_path = public as $$
  insert into public.offer_hits (kind, net) values (p_kind, p_net)
$$;
create function public.report_by_token(p_token text) returns public.report_signups language sql stable security definer set search_path = public as $$
  select s.* from public.report_signups s where coalesce(p_token, '') ~ '^[A-Za-z0-9_-]{43}$' and s.token_hash = public.report_token_hash(p_token)
$$;

create function public.report_signup_join(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; nm text; cid uuid; mb text; dbt text; dc uuid; lid uuid; cf text; sd text; ml text; cid2 uuid; mb2 text;
  dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select * into s from public.report_signups where id = p_id for update;
  if s.id is null then raise exception 'Not found'; end if;
  if s.lead_id is not null and s.contact_id is not null then return jsonb_build_object('contact_id', s.contact_id, 'lead_id', s.lead_id, 'again', true); end if;
  nm := btrim(s.first_name || ' ' || s.last_name);
  select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
  if cid is null then raise exception 'No person'; end if;
  if mb = 'new' then
    update public.crm_contacts set relationship = 'lead', first_name = s.first_name, last_name = s.last_name where id = cid;
  end if;
  perform 1 from public.crm_contacts where id = cid for no key update nowait;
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
  if mb = 'new' then
    perform public.lead_method(cid, 'phone', s.mobile, null, 'given', null, null);   -- a NZ mobile is kept as a mobile (lead_method)
  elsif not exists (select 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm) then
    ml := 'Gave the mobile ' || s.mobile || ' on the form.';
  end if;
  if mb = 'new' and dbt is null then
    select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
  end if;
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
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml), 4000)
     where id = lid and position(ml in coalesce(said, '')) = 0;
  end if;
  update public.report_signups set contact_id = cid, lead_id = lid where id = s.id;
  return jsonb_build_object('contact_id', cid, 'lead_id', lid, 'matched_by', mb, 'doubt', dbt is not null);
end $$;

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

create function public.report_public_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); fn text; ln text; em text; mo text; mn text; ml text; vi text; tg text; wants boolean; age interval;
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;   -- an IPv6 caller's /48 (the door gives it), else none
  s public.report_signups; nid uuid; mailn text;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  if public.offer_hit_count('report_signup', n, null, interval '10 minutes') + public.offer_hit_count('report_spam', n, null, interval '10 minutes') >= 5
     or public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 10
     or (nw is not null and public.offer_hit_count('report_wide', nw, null, interval '1 day') >= 20) then   -- and 20 a day from one IPv6 /48, whichever /64 in it
    return jsonb_build_object('ok', false, 'reason', 'busy_network');
  end if;
  if public.offer_hit_count('report_signup', null, null, interval '1 day') >= 100 then
    perform pg_advisory_xact_lock(hashtext('report-cap'));
    if public.offer_hit_count('report_cap', null, null, interval '1 day') = 0 then
      perform public.report_hit('report_cap', 'site');
      return jsonb_build_object('ok', false, 'reason', 'busy_site', 'tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
    end if;
    return jsonb_build_object('ok', false, 'reason', 'busy_site');
  end if;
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
  if length(em) > 254 or em !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$' then raise exception 'Please check your email address'; end if;
  mn := public.crm_norm_value('mobile', mo);
  if length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$' then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := lower(coalesce(p->>'tag', '')); if tg !~ '^[a-z0-9-]{0,30}$' then tg := ''; end if;
  wants := coalesce(p->>'wants', '') = 'true';   -- the form's tick: wanted, never consent (that is given on the report)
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

create function public.report_public_mailed(p_id uuid, p_kind text, p_error text) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_kind = 'link' then
    update public.report_signups set sent_count = sent_count + case when p_error is null then 1 else 0 end, last_sent_at = case when p_error is null then now() else last_sent_at end,
      send_error = left(p_error, 300) where id = p_id;
  elsif p_kind = 'call' then
    update public.report_signups set call_mailed_at = case when p_error is null then now() else call_mailed_at end, call_mail_error = left(p_error, 300) where id = p_id;
  end if;
end $$;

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
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  for i in 1 .. 8 loop
    begin
      select * into l from public.leads where id = s.lead_id for no key update nowait;
      perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
      perform 1 from public.person_links x
       where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
       for no key update of x nowait;
      perform 1 from public.crm_tasks x where x.lead_id = s.lead_id and x.done_at is null for no key update nowait;
      perform 1 from public.crm_profiles x where x.lead_id = s.lead_id for no key update nowait;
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
  if coalesce(p->>'consent', '') = 'true' and not s.consent then
    update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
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
        update public.leads set kind = 'seller', property_id = pid, place = case when coalesce(btrim(place), '') = '' then left(a, 300) else place end where id = l.id;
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
  select * into l from public.leads where id = l.id;
  if l.kind = 'seller' and s.timing is not null and onlead and l.status = 'open' and l.became_file_at is null and l.connected_at is null then
    select id, contact_id into prof, profwho from public.crm_profiles where lead_id = l.id for no key update;   -- (seventh review) already held
    tf := case s.timing when 'soon' then 'Next 6 months' when 'year' then '6 to 12 months' else 'Keeping an eye on things' end;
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

create or replace function public.agent_leads() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
      || jsonb_build_object('relationship', c.relationship, 'people', public.lead_people_json(l.id), 'doubts', public.lead_doubts_json(l.id))
      || jsonb_build_object('card_doc_id', public.lead_card_doc(l.id))   -- 063: the picture Tim picked for the card, while it is still one of the goal's pictures
      || jsonb_build_object('came_from', l.came_from)   -- 068: where the lead came from (the sales report's leads say so on the list)
      order by l.created_at desc), '[]'::jsonb)
    from public.leads l left join public.properties p on p.id = l.property_id left join public.crm_contacts c on c.id = l.contact_id);
end $$;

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

  -- ── applying 068 changes nothing stored, and no other function, trigger, policy or grant ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.leads q;
  out := out || case when v_x = leads_before then 'no lead changed; ' else 'A LEAD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.market_sales q;
  out := out || case when v_x = sales_before then 'no sale changed; ' else 'A SALE CHANGED; ' end;
  out := out || 'the sign-ups start empty: ' || (not exists (select 1 from public.report_signups)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_leads' and p.proname !~ '^report_' and p.proname <> 'agent_report_signups';   -- (practice run on live, 18 Dec) only 068's own: live already has agent_report_imported
  out := out || case when v_x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  select md5(regexp_replace(regexp_replace(prosrc, '\n[^\n]*-- 068:[^\n]*', ''), '\n[ \t]*--[^\n]*', '', 'g')) into v_x from pg_proc where oid = 'public.agent_leads()'::regprocedure;
  out := out || case when v_x = al_before then 'agent_leads as before but its one 068 line; ' else 'AGENT_LEADS CHANGED BEYOND ITS 068 LINE; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger
   where not tgisinternal and tgname <> 'touch_report_signups';
  out := out || case when v_x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q where q.tablename <> 'report_signups';
  out := out || case when v_x = pol_before then 'policies on existing tables unchanged; ' else 'A POLICY CHANGED; ' end;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into v_x
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage') and q.table_name not in ('report_signups', 'report_cache');
  out := out || case when v_x = grants_before then 'grants on existing tables unchanged; ' else 'A TABLE GRANT CHANGED; ' end;
  -- the widened checks keep every old value
  begin insert into public.offer_hits (kind, net) values ('info', 'rb'), ('bad', 'rb'), ('submit', 'rb'), ('ai', 'rb'), ('sign_code', 'rb'), ('sign_try', 'rb'), ('sign_change', 'rb'), ('report_info', 'rb'); ok := true;
  exception when others then ok := false; end;
  begin insert into public.offer_hits (kind, net) values ('rb_other', 'rb'); ok := false; exception when check_violation then null; end;
  out := out || 'offer_hits takes the old kinds and report_*, nothing else: ' || ok || '; ';
  delete from public.offer_hits where net = 'rb';
  -- who may do what: anon and signed-in people reach no report function and no sign-up row; only the service role runs the door
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and has_function_privilege('service_role', p.oid, 'execute'))
    into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'report\_public\_%';
  out := out || 'the door''s six functions: service role only: ' || (ok and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname like 'report\_public\_%') = 6) || '; ';
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute'))
    into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'report\_%' and p.proname not like 'report\_public\_%';
  out := out || 'the helpers: nobody signed in or anonymous: ' || ok || '; ';
  out := out || 'agent_report_signups: signed in yes, anon no; no "Not them" function, person_links untouched: ' || (has_function_privilege('authenticated', 'public.agent_report_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_signups(uuid)', 'execute')
    and to_regproc('public.agent_report_unjoin') is null and pg_get_constraintdef((select oid from pg_constraint where conname = 'person_links_matched_by_check')) !~ 'mobile') || '; ';
  out := out || 'the cache: nobody signed in or anonymous reads it, row level security on: ' || (not has_table_privilege('anon', 'public.report_cache', 'select') and not has_table_privilege('authenticated', 'public.report_cache', 'select')
    and (select relrowsecurity from pg_class where oid = 'public.report_cache'::regclass)) || '; ';
  out := out || 'sign-ups: anon none, signed in read only (agents by policy), row level security on: '
    || (not has_table_privilege('anon', 'public.report_signups', 'select') and not has_table_privilege('anon', 'public.report_signups', 'insert')
        and has_table_privilege('authenticated', 'public.report_signups', 'select') and not has_table_privilege('authenticated', 'public.report_signups', 'insert')
        and not has_table_privilege('authenticated', 'public.report_signups', 'update') and not has_table_privilege('authenticated', 'public.report_signups', 'delete')
        and (select relrowsecurity from pg_class where oid = 'public.report_signups'::regclass)) || E';\n';

  -- ── invented sales: homes in the window, and what is never in the report ──
  insert into public.market_sales (suburb, sold_on, price, address, property_type, bedrooms, floor_m2, land_m2, days_to_sell, source, source_ref, photos) values
    ('Rbvale', td - 5, 600000, '1 Rbtest Street', 'House', 3, 120, 500, 20, 'other', 'rb-sr-1', '[{"path":"sales/rb/1b.jpg","position":2},{"path":"sales/rb/1a.jpg","position":1},{"path":"../rb/x.jpg","position":3}]'),
    ('St Rbclair', td - 15, 700000, '2 Rbtest Street', 'House', 4, 150, 600, 30, 'other', 'rb-sr-2', '[]'),
    ('Saint Rbclair', td - 25, 800000, '3 Rbtest Street', 'Townhouse', 4, 160, 300, 40, 'other', 'rb-sr-3', '[]'),
    ('St. Rbclair', td - 26, 820000, '4 Rbtest Street', 'House', 3, 140, 650, 18, 'other', 'rb-sr-4', '[]'),
    ('Rbhill', td - 30, 500000, '5 Rbtest Street', 'House', 2, 90, 400, 22, 'other', 'rb-sr-5', '[]'),
    ('Rbdale', td - 31, 510000, '6 Rbtest Street', 'House', 2, 95, 420, 24, 'other', 'rb-sr-6', '[]'),
    ('Rbvale', td - 35, 3200000, '7 Rbtest Road', 'Livestock - Finishing', null, null, 500000, 90, 'other', 'rb-sr-7', '[]'),
    ('Rbvale', td - 36, 250000, '8 Rbtest Road', 'Section', null, null, 700, 60, 'other', 'rb-sr-8', '[]'),
    ('Rbvale', td - 37, 640000, '9 Rbtest Road', 'House', 3, 110, 500, 33, 'other', 'rb-sr-9', '[]'),
    ('Rbvale', td - 400, 450000, '10 Rbtest Road', 'House', 3, 110, 500, 33, 'other', 'rb-sr-10', '[]');
  select id into v_s1 from public.market_sales where source_ref = 'rb-sr-1';
  select id into v_s2 from public.market_sales where source_ref = 'rb-sr-2';
  select id into v_s7 from public.market_sales where source_ref = 'rb-sr-7';
  select id into v_s8 from public.market_sales where source_ref = 'rb-sr-8';
  select id into v_s9 from public.market_sales where source_ref = 'rb-sr-9';
  select id into v_s3 from public.market_sales where source_ref = 'rb-sr-10';
  update public.market_sales set left_out = true, left_out_by = 'rb', left_out_at = now() where id = v_s9;
  -- a correction applies (the library's own reading): sale 2's price corrected
  insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, set_by) select coalesce(addr_key, 'sale:' || id), id, sold_on, 'price', '710000', 'rb' from public.market_sales where id = v_s2;
  insert into public.suburb_groups (name, suburbs, mode) values ('Rbhill suburbs', array['Rbhill', 'Rbdale', 'St Rbclair'], 'one_suburb'), ('Rb never', array['Rbvale', 'Rbhill'], 'never_mix');
  if not exists (select 1 from public.header_clips where archived_at is null) then
    -- (fifth review) live's guard_header_clip takes a clip only once its file is in storage (the stand-in has the guard now too); live
    -- has clips, so this never runs there
    insert into storage.objects (bucket_id, name, metadata) values ('header-library', 'clips/rb-default.mp4', '{"mimetype":"video/mp4","size":"1000"}'),
      ('header-library', 'stills/rb-default.jpg', '{"mimetype":"image/jpeg","size":"100"}'), ('header-library', 'clips/rb-botanic.mp4', '{"mimetype":"video/mp4","size":"1000"}'),
      ('header-library', 'stills/rb-botanic.jpg', '{"mimetype":"image/jpeg","size":"100"}');
    insert into public.header_clips (title, path, still_path, credit, mime_type, is_default) values ('Rb default', 'clips/rb-default.mp4', 'stills/rb-default.jpg', 'Rb', 'video/mp4', true),
      ('Botanical gardens aerial', 'clips/rb-botanic.mp4', 'stills/rb-botanic.jpg', 'Rb', 'video/mp4', false);
  end if;
  if not exists (select 1 from public.tim_reviews where ticked and removed_at is null and rating = 5) then
    insert into public.tim_reviews (profile, ref, reviewer, rating, reviewed_on, body, ticked, gathered_at) values ('Tim McGuire', 'rb-review-1', 'Rb T.', 5, td - 20, 'Rb review words.', true, now());
  end if;

  -- ── open: the teaser for anyone, no address, price or photo of any sale ──
  j := public.report_public_open('rb-net-open');
  out := out || 'open ok: ' || (j->>'ok') || '; window ' || (j->>'to' = td::text and j->>'from' = (td - interval '12 months')::date::text) || '; ';
  out := out || 'Rbvale counts 1 home (farm, section, left out and old sale not counted): ' || ((j->'suburbs'->>'Rbvale') = '1') || '; ';
  out := out || 'St, St. and Saint Rbclair are one suburb "Saint Rbclair" with 3: ' || ((j->'suburbs'->>'Saint Rbclair') = '3' and not (j->'suburbs' ? 'St Rbclair')) || '; ';
  out := out || 'no address, price or sale id in the teaser: ' || (j::text !~ 'Rbtest' and j::text !~ '600000' and position(v_s1::text in j::text) = 0) || '; ';
  out := out || 'the one-suburb group comes as one area with one spelling (never-mix groups don''t): '
    || coalesce((select g->'suburbs' = '["Rbdale", "Rbhill", "Saint Rbclair"]'::jsonb from jsonb_array_elements(j->'groups') g where g->>'name' = 'Rbhill suburbs'), false)
    || ' / ' || (not exists (select 1 from jsonb_array_elements(j->'groups') g where g->>'name' = 'Rb never')) || '; ';
  out := out || 'header, review and contact: ' || (j->'look'->'header'->>'path' ~ '^clips/' and (j->'look'->'review'->>'rating') = '5' and jsonb_typeof(j->'look'->'contact') = 'object') || '; ';
  out := out || 'no consent words in the teaser (the question is on the report only): ' || (not (j ? 'consent_words') and not (j ? 'consent_ask')) || '; ';
  out := out || 'the teaser reads only the cache''s teaser, never its rows: ' || ((select regexp_replace(prosrc, '--[^\n]*', '', 'g') !~ 'rows' from pg_proc where oid = 'public.report_public_open(text)'::regprocedure)
    and exists (select 1 from public.report_cache where id = 1)) || '; ';
  out := out || 'a stamp: ' || (j->>'stamp' ~ '^[0-9]{13}\.[0-9a-f]{32}$' and public.report_stamp_age(j->>'stamp') < interval '5 seconds') || E';\n';
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);

  -- ── signup: the bot guard, the checks, one row per email, the same link again within the limits ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-a', true);
  out := out || 'the hidden field: told it went, nothing kept: ' || (j->>'ok' = 'true' and j->>'send' = 'false' and j->>'reason' = 'spam' and not exists (select 1 from public.report_signups)) || '; ';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint)), 'rb-net-a');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', left(good, 14) || '0000000000000000000000000000000f'), 'rb-net-a');
  out := out || 'a form sent at once, or with a forged stamp, or none: spam, nothing kept: ' || (j->>'reason' = 'spam' and j2->>'reason' = 'spam'
    and public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901'), 'rb-net-a')->>'reason' = 'spam'
    and public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 90000) * 1000)::bigint)), 'rb-net-a')->>'reason' = 'spam'
    and not exists (select 1 from public.report_signups)) || '; ';
  ok := true;
  begin perform public.report_public_signup(jsonb_build_object('first_name', '', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-b'); ok := false; exception when others then ok := ok and sqlerrm = 'Please add your first and last name'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rb<b>', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-b'); ok := false; exception when others then ok := ok and sqlerrm = 'Please check your name: letters only'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one.example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-b'); ok := false; exception when others then ok := ok and sqlerrm = 'Please check your email address'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '03 477 0000', 'stamp', good), 'rb-net-b'); ok := false; exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  begin perform public.report_public_signup('[]', 'rb-net-b'); ok := false; exception when others then ok := ok and sqlerrm = 'Please fill in the form'; end;
  out := out || 'name, email, mobile and the form checked, in plain words: ' || ok || '; ';
  -- (third review) one strict email shape: nothing the one sender could read as two addresses, or as a name and an address
  ok := true;
  foreach v_x in array array['rb-x@example.com,', 'rb-x@example.com;rb-y.example', 'rb-x@example.com, rb-y@example.com', 'rb-x@example.com,rb-y@example.com', '<rb-x@example.com>',
      'Rb <rb-x@example.com>', '"rb x"@example.com', 'rb x@example.com', 'rb-x@example', 'rb-x@-example.com', 'rb-x@example-.com', 'rb(x)@example.com', 'rb:x@example.com',
      E'rb\\x@example.com', 'rb-x@example.c', 'rb-x@@example.com', 'rb-x@example.com.', 'rb-x@example..com', E'rb-x@example.com\nBcc: rb-y@example.com'] loop
    begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', v_x, 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-b'); ok := false; raise notice 'TAKEN %', v_x;
    exception when others then ok := ok and sqlerrm = 'Please check your email address'; end;
  end loop;
  begin insert into public.report_signups (token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash)
    values (repeat('a', 64), 'Rbtest', 'One', 'rb-x@example.com,', '029 9999 9901', '02999999901', 'online', repeat('b', 64)); ok := false;
  exception when check_violation then null; end;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Shape', 'email', 'Rb.O''Shape+news@Mail.Example.com', 'mobile', '029 9999 9935', 'stamp', good), 'rb-net-p2');
  out := out || 'the email''s one strict shape: a comma, semicolon, space, bracket, quote, colon, backslash or a part address refused, in the form and the table; an ordinary one taken: '
    || (ok and j->>'send' = 'true' and j->>'email' = 'rb.o''shape+news@mail.example.com') || '; ';
  delete from public.report_signups where email = 'rb.o''shape+news@mail.example.com';
  -- the first sign-up: print, a tag, the tick
  j := public.report_public_signup(jsonb_build_object('first_name', ' Rbtest ', 'last_name', 'One', 'email', ' RB-One@Example.com', 'mobile', '029 9999 9901', 'stamp', good,
    'via', 'print', 'tag', 'Rb-Flyer', 'wants', 'true', 'consent', 'true', 'mainly', 'selling'), 'rb-net-b');
  tk1 := j->>'token'; select * into v_r from public.report_signups where id = (j->>'id')::uuid;
  out := out || 'signed up: send the link: ' || (j->>'send' = 'true' and j->>'email' = 'rb-one@example.com' and j->>'first_name' = 'Rbtest') || '; ';
  out := out || 'the token is 43 characters, never stored, only its SHA-256: ' || (tk1 ~ '^[A-Za-z0-9_-]{43}$' and v_r.token_hash = encode(extensions.digest(tk1, 'sha256'), 'hex')
    and (select count(*) from public.report_signups s where to_jsonb(s)::text like '%' || tk1 || '%') = 0) || '; ';
  out := out || 'kept as typed (trimmed, email lower), print, tag, mainly: ' || (v_r.first_name = 'Rbtest' and v_r.email = 'rb-one@example.com' and v_r.mobile_norm = '02999999901'
    and v_r.via = 'print' and v_r.tag = 'rb-flyer' and v_r.mainly = 'selling') || '; ';
  out := out || 'the form''s tick kept as wanted only, never consent (a "consent" sent to the form is ignored): ' || (v_r.wants_update and not v_r.consent and v_r.consent_at is null and v_r.consent_words is null) || '; ';
  out := out || 'the network as a fingerprint only: ' || (v_r.net_hash = public.offer_net('rb-net-b')) || '; ';
  out := out || 'nothing made yet (no person, no lead until the link is opened): ' || (v_r.contact_id is null and v_r.lead_id is null and (select count(*) from public.crm_contacts) = contacts_before) || '; ';
  -- the same email again before the first open: the same row and link sent again; nothing first typed is written over
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbother', 'last_name', 'Uno', 'email', 'rb-one@example.com', 'mobile', '029 9999 9919', 'stamp', good, 'wants', 'false', 'mainly', 'buying'), 'rb-net-c');
  select * into v_r from public.report_signups where email = 'rb-one@example.com';
  out := out || 'again before opening: the same row and link, the first name, mobile, tick, mainly and tag kept: ' || (j->>'send' = 'true' and j->>'token' = tk1 and j->>'first_name' = 'Rbtest'
    and (select count(*) from public.report_signups) = 1 and v_r.first_name = 'Rbtest' and v_r.last_name = 'One' and v_r.mobile_norm = '02999999901'
    and v_r.via = 'print' and v_r.tag = 'rb-flyer' and v_r.wants_update and not v_r.consent and v_r.mainly = 'selling') || '; ';
  -- and a tick on a repeat is not taken either (only the person's own first answer counts)
  perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Pend', 'email', 'rb-pend@example.com', 'mobile', '029 9999 9930', 'stamp', good), 'rb-net-p');
  perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Pend', 'email', 'rb-pend@example.com', 'mobile', '029 9999 9930', 'stamp', good, 'wants', 'true'), 'rb-net-p');
  out := out || 'a tick on a repeat before opening: not taken: ' || (select not wants_update and not consent and consent_at is null from public.report_signups where email = 'rb-pend@example.com') || '; ';
  -- a mobile from overseas: + and the country code, its shape only; a NZ landline, or + with no country code, refused
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Abroad', 'email', 'rb-abroad@example.com', 'mobile', '+44 7700 900123', 'stamp', good), 'rb-net-p');
  ok := j->>'send' = 'true' and (select mobile = '+44 7700 900123' and mobile_norm = '+447700900123' from public.report_signups where email = 'rb-abroad@example.com');
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Abroad', 'email', 'rb-abroad2@example.com', 'mobile', '+64 3 477 0000', 'stamp', good), 'rb-net-p'); ok := false; exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Abroad', 'email', 'rb-abroad2@example.com', 'mobile', '+0 7700 900123', 'stamp', good), 'rb-net-p'); ok := false; exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Abroad', 'email', 'rb-abroad2@example.com', 'mobile', '+44 77', 'stamp', good), 'rb-net-p'); ok := false; exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  out := out || 'a mobile from overseas (+ and the country code) taken; a landline, no country code or too short refused: ' || ok || '; ';
  -- a name typed on a phone: curly apostrophe and a non-breaking hyphen
  j := public.report_public_signup(jsonb_build_object('first_name', E'Rbtest\u2011Ann', 'last_name', E'O\u2019Neill', 'email', 'rb-oneill@example.com', 'mobile', '029 9999 9931', 'stamp', good), 'rb-net-p');
  out := out || 'O’Neill and a non-breaking hyphen, as a phone types them: taken, kept plain: ' || (j->>'send' = 'true' and (select first_name = 'Rbtest-Ann' and last_name = 'O''Neill' from public.report_signups where email = 'rb-oneill@example.com'))
    || ' / ' || (public.report_name_clean(E' Rb\u2018test\u02BCs \u00A0 Rb\u2010one\u2013two ') = 'Rb''test''s Rb-one-two') || '; ';
  delete from public.report_signups where email in ('rb-pend@example.com', 'rb-oneill@example.com', 'rb-abroad@example.com');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-c');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'One', 'email', 'rb-one@example.com', 'mobile', '029 9999 9901', 'stamp', good), 'rb-net-c');
  out := out || 'three emails to one address a day, then told it went without sending: ' || (j->>'send' = 'true' and j2->>'send' = 'false' and j2->>'reason' = 'already_sent' and j2->>'token' is null) || '; ';
  -- the network limit: 5 in 10 minutes (spam counted too)
  for v_n in 1 .. 4 loop
    j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Net', 'email', 'rb-net' || v_n || '@example.com', 'mobile', '029 9999 9950', 'stamp', good), 'rb-net-d');
  end loop;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Net', 'email', 'rb-net5@example.com', 'mobile', '029 9999 9950', 'stamp', good), 'rb-net-d', true);
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Net', 'email', 'rb-net6@example.com', 'mobile', '029 9999 9950', 'stamp', good), 'rb-net-d');
  out := out || 'five sign-ups a network in 10 minutes (spam counted), then busy: ' || (j->>'reason' = 'spam' and j2->>'ok' = 'false' and j2->>'reason' = 'busy_network'
    and not exists (select 1 from public.report_signups where email = 'rb-net6@example.com')) || E';\n';
  delete from public.report_signups where email like 'rb-net_@example.com';
  -- and 10 a network a day (earlier in the day, so the 10 minute limit is clear)
  insert into public.offer_hits (kind, net, at) select 'report_signup', public.offer_net('rb-net-day'), now() - interval '2 hours' from generate_series(1, 9);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Day', 'email', 'rb-day1@example.com', 'mobile', '029 9999 9951', 'stamp', good), 'rb-net-day');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Day', 'email', 'rb-day2@example.com', 'mobile', '029 9999 9951', 'stamp', good), 'rb-net-day');
  out := out || 'ten sign-ups a network a day, then busy: ' || (j->>'send' = 'true' and j2->>'reason' = 'busy_network' and not exists (select 1 from public.report_signups where email = 'rb-day2@example.com')) || '; ';
  delete from public.report_signups where email like 'rb-day_@example.com'; delete from public.offer_hits where net = public.offer_net('rb-net-day');
  -- (third review) an IPv6 caller's /48, the door's second key: 20 a day across every /64 in it (spam counted); an IPv4 caller has no second key
  insert into public.offer_hits (kind, net, at) select 'report_wide', public.offer_net('wide:2001:db8:aaaa::/48'), now() - interval '3 hours' from generate_series(1, 18);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Wide', 'email', 'rb-wide1@example.com', 'mobile', '029 9999 9952', 'stamp', good), '2001:db8:aaaa:1::/64', true, '2001:db8:aaaa::/48');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Wide', 'email', 'rb-wide2@example.com', 'mobile', '029 9999 9952', 'stamp', good), '2001:db8:aaaa:2::/64', false, '2001:db8:aaaa::/48');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Wide', 'email', 'rb-wide3@example.com', 'mobile', '029 9999 9952', 'stamp', good), '2001:db8:aaaa:3::/64', false, '2001:db8:aaaa::/48');
  out := out || 'twenty sign-ups a day from one IPv6 /48 (spam counted), whichever /64, then busy: ' || (j->>'send' = 'true' and j2->>'ok' = 'false' and j2->>'reason' = 'busy_network'
    and not exists (select 1 from public.report_signups where email = 'rb-wide3@example.com') and public.offer_hit_count('report_wide', public.offer_net('wide:2001:db8:aaaa::/48'), null, interval '1 day') = 20
    and public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Wide', 'email', 'rb-wide3@example.com', 'mobile', '029 9999 9952', 'stamp', good), '2001:db8:bbbb:3::/64', false, '2001:db8:bbbb::/48')->>'send' = 'true'
    and not exists (select 1 from public.offer_hits where kind = 'report_wide' and net = public.offer_net('wide:') )) || '; ';
  delete from public.report_signups where email like 'rb-wide_@example.com'; delete from public.offer_hits where kind = 'report_wide';

  -- ── mailed: the edge function's record of each send ──
  perform public.report_public_mailed(v_r.id, 'link', null); perform public.report_public_mailed(v_r.id, 'link', 'Rb failure');
  select * into v_r from public.report_signups where id = v_r.id;
  out := out || 'sent counted, a failure kept: ' || (v_r.sent_count = 1 and v_r.last_sent_at is not null and v_r.send_error = 'Rb failure') || E';\n';

  -- ── report: a link that isn't live; the first open makes ONE person and ONE lead; a second open makes nothing more ──
  j := public.report_public_report('x' || repeat('a', 42), 'rb-net-e'); j2 := public.report_public_report('not a token', 'rb-net-e');
  out := out || 'a token that isn''t live: closed, counted: ' || (j->>'reason' = 'closed' and j2->>'reason' = 'closed' and public.offer_hit_count('report_bad', public.offer_net('rb-net-e'), null, interval '1 hour') = 2) || '; ';
  j := public.report_public_report(tk1, 'rb-net-e');
  select * into v_r from public.report_signups where id = v_r.id;
  out := out || 'opened: ok, first name: ' || (j->>'ok' = 'true' and j->>'first_name' = 'Rbtest') || '; ';
  select count(*) into v_n from jsonb_array_elements(j->'rows') e where e->>1 like '%Rbtest%';
  out := out || 'the report''s Rb rows: 6 homes (no farm, section, left out or old sale): ' || (v_n = 6) || '; ';
  out := out || 'a row: [id, address, suburb, date, price, beds, floor, land, days, photos], corrections applied, one spelling: '
    || coalesce((select e = jsonb_build_array(v_s2, '2 Rbtest Street', 'Saint Rbclair', td - 15, 710000, 4, 150.0, 600.0, 30, 0) from jsonb_array_elements(j->'rows') e where e->>0 = v_s2::text), false)
    || ' / ' || coalesce((select (e->>9)::int = 3 from jsonb_array_elements(j->'rows') e where e->>0 = v_s1::text), false) || '; ';
  out := out || 'newest first: ' || coalesce((select bool_and(a >= b) from (select (e->>3)::date a, lead((e->>3)::date) over (order by o) b from jsonb_array_elements(j->'rows') with ordinality q(e, o)) z where b is not null), true) || '; ';
  out := out || 'one person, one lead, joined to the sign-up: ' || (v_r.contact_id is not null and v_r.lead_id is not null and v_r.opened_at is not null and v_r.open_count = 1
    and (select count(*) from public.crm_contacts) = contacts_before + 1) || '; ';
  v_cid := v_r.contact_id; v_lid := v_r.lead_id;
  out := out || 'the person: a new lead with the name, email and mobile given; the form''s tick and the open give no consent: ' || coalesce((select c.relationship = 'lead' and c.display_name = 'Rbtest One'
      and c.marketing_consent is distinct from 'opted_in' and c.consent_at is null and not v_r.consent and v_r.wants_update
      and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = 'rb-one@example.com' and m.got = 'given')
      and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'mobile' and m.value_norm = '02999999901' and m.got = 'given')
    from public.crm_contacts c where c.id = v_cid), false) || '; ';
  out := out || 'the lead: buyer-style, from the printed QR code with its tag (the first typed), not connected, nothing to LockedOn, the person first: '
    || coalesce((select l.kind = 'buyer' and l.place = '' and l.property_id is null and l.came_from = 'Dunedin sales report, printed QR code (rb-flyer)' and l.created_by = 'sales report'
      and l.connected_at is null and l.lockedon_added_at is null and l.status = 'open' and l.contact_id = v_cid and l.said like 'Asked for the Dunedin sales report on %. Mainly selling.'
      and exists (select 1 from public.lead_people p where p.lead_id = l.id and p.contact_id = v_cid and p.connect_first)
      and exists (select 1 from public.person_links p where p.source = 'lead' and p.source_id = l.id and p.contact_id = v_cid and p.matched_by = 'new')
    from public.leads l where l.id = v_lid), false) || '; ';
  j := public.report_public_report(tk1, 'rb-net-e');
  select * into v_r from public.report_signups where id = v_r.id;
  out := out || 'the report asks the market update question first (they ticked the form), with the button''s exact words: ' || (j->'more'->>'wants' = 'true' and j->'more'->>'consent' = 'false'
    and j->'consent_ask'->>'button' = 'Yes, send me Tim''s monthly Dunedin market update' and j->'consent_ask'->>'note' = 'By email, once a month. Unsubscribe any time.'
    and public.report_consent_words() = 'Yes, send me Tim''s monthly Dunedin market update. By email, once a month. Unsubscribe any time.') || '; ';
  out := out || 'opened again: nothing more made: ' || (j->>'ok' = 'true' and v_r.open_count = 2 and v_r.contact_id = v_cid and v_r.lead_id = v_lid
    and (select count(*) from public.crm_contacts) = contacts_before + 1 and (select count(*) from public.leads where contact_id = v_cid) = 1) || '; ';
  -- the same email after the first open (the next day: its three emails a day are used up): nothing changes but a new yes
  delete from public.offer_hits where kind = 'report_send' and net = public.offer_net('mail:rb-one@example.com');
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbother', 'last_name', 'Name', 'email', 'rb-one@example.com', 'mobile', '029 9999 9909', 'stamp', good), 'rb-net-f');
  select * into v_r from public.report_signups where id = v_r.id;
  out := out || 'signing up again after opening: the same link, nothing typed changes: ' || (j->>'token' = tk1 and v_r.first_name = 'Rbtest' and v_r.mobile_norm = '02999999901') || E';\n';

  -- ── the matching: ONLY by the proven email (with a name that fits); a shared mobile or name is a new person, flagged for Tim ──
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Two', 'Rbtest Two', 'contact', 'unknown') returning id into v_c1;
  perform public.lead_method(v_c1, 'email', 'rb-two@example.com', null, 'given', null, null);
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Three', 'Rbtest Three', 'contact', 'unknown') returning id into v_c2;
  perform public.lead_method(v_c2, 'phone', '029 9999 9903', null, 'given', null, null);
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Four', 'Rbtest Four', 'contact', 'unknown') returning id into v_c3;
  perform public.lead_method(v_c3, 'email', 'rb-four@example.com', null, 'given', null, null);
  perform public.lead_method(v_c3, 'email', 'rb-four-b@example.com', null, 'given', null, null);
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Five', 'Rbtest Five', 'contact', 'unknown') returning id into v_c4;
  perform public.lead_method(v_c4, 'phone', '029 9999 9905', null, 'given', null, null);
  -- a phone-only record with no name (a number typed in once): never joined by its mobile
  insert into public.crm_contacts (kind, display_name, relationship, marketing_consent) values ('person', '029 9999 9906', 'lead', 'unknown') returning id into v_c5;
  perform public.lead_method(v_c5, 'phone', '029 9999 9906', null, 'given', null, null);
  -- (third review) a record that already has the number the form gives
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Twelve', 'Rbtest Twelve', 'contact', 'unknown') returning id into v_c10;
  perform public.lead_method(v_c10, 'email', 'rb-twelve@example.com', null, 'given', null, null);
  perform public.lead_method(v_c10, 'phone', '029 9999 9963', null, 'given', null, null);
  select count(*) into v_m from public.crm_contacts;
  -- 2: the same email and name: that person (connected at once: already a contact), the mobile added
  tk2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Two', 'email', 'rb-two@example.com', 'mobile', '029 9999 9902', 'stamp', good), 'rb-net-g')->>'token';
  j := public.report_public_report(tk2, 'rb-net-g'); select * into v_r from public.report_signups where email = 'rb-two@example.com';
  out := out || 'same email and name: joined, connected at once, no tick no consent change: ' || (v_r.contact_id = v_c1
    and (select connected_at is not null from public.leads where id = v_r.lead_id) and (select matched_by from public.person_links where source = 'lead' and source_id = v_r.lead_id) = 'email'
    and (select marketing_consent from public.crm_contacts where id = v_c1) = 'unknown') || '; ';
  -- (third review) the mobile is typed, never proven: never added to a record found by the email, kept in the lead's words instead
  out := out || 'and the mobile typed on the form NOT added to their record, but in the lead''s words: ' || (not exists (select 1 from public.crm_contact_methods where contact_id = v_c1 and value_norm = '02999999902')
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c1 and kind in ('mobile', 'phone'))
    and (select said like '%Gave the mobile 029 9999 9902 on the form.%' from public.leads where id = v_r.lead_id)) || '; ';
  -- 3: the same email, another name: a separate person, flagged "Same person?"
  tk3 := public.report_public_signup(jsonb_build_object('first_name', 'Rbother', 'last_name', 'Person', 'email', 'rb-two@example.com', 'mobile', '029 9999 9912', 'stamp', good), 'rb-net-g')->>'token';
  out := out || 'the same email after opening: the same sign-up and link: ' || (tk3 = tk2) || '; ';
  -- a second email of Rbtest Four's: the same open sales report lead
  tk4 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Four', 'email', 'rb-four@example.com', 'mobile', '029 9999 9904', 'stamp', good), 'rb-net-g')->>'token';
  j := public.report_public_report(tk4, 'rb-net-g');
  tk5 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Four', 'email', 'rb-four-b@example.com', 'mobile', '029 9999 9904', 'stamp', good), 'rb-net-g')->>'token';
  j := public.report_public_report(tk5, 'rb-net-g');
  out := out || 'a person with an open sales report lead keeps that one: ' || ((select count(distinct lead_id) from public.report_signups where email like 'rb-four%') = 1
    and (select count(*) from public.leads where contact_id = v_c3) = 1) || '; ';
  out := out || 'their mobile in that lead''s words once, never on their record: ' || ((select (length(said) - length(replace(said, 'Gave the mobile 029 9999 9904', ''))) / length('Gave the mobile 029 9999 9904') from public.leads where contact_id = v_c3) = 1
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c3 and kind in ('mobile', 'phone'))) || '; ';
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Twelve', 'email', 'rb-twelve@example.com', 'mobile', '+64 29 9999 9963', 'stamp', good), 'rb-net-g2')->>'token';
  select count(*) into v_n from public.crm_contact_methods where contact_id = v_c10;
  perform public.report_public_report(tk10, 'rb-net-g2');
  out := out || 'a mobile their record already has: nothing added, nothing said: ' || ((select count(*) from public.crm_contact_methods where contact_id = v_c10) = v_n
    and (select l.contact_id = v_c10 and l.said not like '%Gave the mobile%' from public.leads l join public.report_signups s on s.lead_id = l.id where s.email = 'rb-twelve@example.com')) || '; ';
  -- no one has the email; the mobile is Rbtest Three's and the name fits: still a new person (a mobile is typed, never proven), with
  -- "Same person?" for Tim, and nothing at all written to Rbtest Three's record
  select count(*) into v_n from public.crm_contact_methods where contact_id = v_c2;
  tk6 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Three', 'email', 'rb-three@example.com', 'mobile', '+64 29 9999 9903', 'stamp', good, 'wants', 'true'), 'rb-net-h')->>'token';
  j := public.report_public_report(tk6, 'rb-net-h'); select * into v_r from public.report_signups where email = 'rb-three@example.com';
  out := out || 'a new email, a known mobile and a name that fits: a new person, never joined, "Same person?" for Tim: ' || (v_r.contact_id <> v_c2
    and coalesce((select matched_by = 'new' and doubt like 'Same name and the same number as Rbtest Three%' and doubt_contact_id = v_c2 from public.person_links where source = 'lead' and source_id = v_r.lead_id), false)
    and (select relationship = 'lead' from public.crm_contacts where id = v_r.contact_id) and (select connected_at is null from public.leads where id = v_r.lead_id)) || '; ';
  out := out || 'and Rbtest Three''s record untouched (no email, no consent): ' || ((select count(*) from public.crm_contact_methods where contact_id = v_c2) = v_n
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c2 and kind = 'email') and (select marketing_consent from public.crm_contacts where id = v_c2) = 'unknown') || '; ';
  out := out || 'Tim''s side lists the "Same person?": ' || exists (select 1 from jsonb_array_elements(public.lead_doubts_json(v_r.lead_id)) e where e->>'other_id' = v_c2::text and e->>'contact_id' = v_r.contact_id::text) || '; ';
  -- the mobile is on a record with no name: never joined; a new person, flagged "Same person?" in plain words; that record untouched
  tk2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbstranger', 'last_name', 'Person', 'email', 'rb-stranger@example.com', 'mobile', '029 9999 9906', 'stamp', good, 'wants', 'true'), 'rb-net-h')->>'token';
  j := public.report_public_report(tk2, 'rb-net-h'); select * into v_r from public.report_signups where email = 'rb-stranger@example.com';
  out := out || 'a known mobile on a record with no name: a new person, flagged for Tim, that record untouched: ' || (v_r.contact_id <> v_c5
    and coalesce((select matched_by = 'new' and doubt_contact_id = v_c5 and doubt like 'Same number as 029 9999 9906%' from public.person_links where source = 'lead' and source_id = v_r.lead_id), false)
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c5 and kind = 'email')
    and (select marketing_consent from public.crm_contacts where id = v_c5) = 'unknown'
    and (select marketing_consent from public.crm_contacts where id = v_r.contact_id) = 'unknown') || '; ';
  -- the mobile is Rbtest Five's but the name doesn't fit: a new person, flagged "Same person?", never joined
  tk7 := public.report_public_signup(jsonb_build_object('first_name', 'Rbnotfive', 'last_name', 'Other', 'email', 'rb-notfive@example.com', 'mobile', '029 9999 9905', 'stamp', good), 'rb-net-h')->>'token';
  j := public.report_public_report(tk7, 'rb-net-h'); select * into v_r from public.report_signups where email = 'rb-notfive@example.com';
  out := out || 'a known mobile with another name: a new person, flagged for Tim: ' || (v_r.contact_id <> v_c4
    and coalesce((select matched_by = 'new' and doubt_contact_id = v_c4 and doubt like 'Same number as%' from public.person_links where source = 'lead' and source_id = v_r.lead_id), false)
    and (select relationship from public.crm_contacts where id = v_r.contact_id) = 'lead') || '; ';
  -- the same email as Rbtest Two with another name (a fresh row, as if the first were removed): a separate person, flagged
  update public.report_signups set email = 'rb-two-old@example.com' where email = 'rb-two@example.com';
  perform public.lead_method(v_c1, 'email', 'rb-two-old@example.com', null, 'given', null, null);   -- (fifth review) the renamed sign-up's email on their record too
  tk3 := public.report_public_signup(jsonb_build_object('first_name', 'Rbother', 'last_name', 'Person', 'email', 'rb-two@example.com', 'mobile', '029 9999 9912', 'stamp', good), 'rb-net-i')->>'token';
  j := public.report_public_report(tk3, 'rb-net-i'); select * into v_r from public.report_signups where email = 'rb-two@example.com';
  out := out || 'a known email with another name: a separate person, flagged for Tim: ' || (v_r.contact_id <> v_c1
    and coalesce((select matched_by = 'new' and doubt_contact_id = v_c1 and doubt like 'Same email as another person%' from public.person_links where source = 'lead' and source_id = v_r.lead_id), false)) || '; ';
  out := out || 'people made in all: 4 new (only the two by the proven email joined): ' || ((select count(*) from public.crm_contacts) = v_m + 4) || E';\n';

  -- ── photos: only after the first open, at most 24, paths only from the report's own homes; the suburb noted ──
  j := public.report_public_photos(tk7, 'rb-net-j', array[v_s1, v_s7, v_s8, v_s9, v_s3], 'saint-rbclair');
  out := out || 'photos: the home''s in order, a bad path dropped, farm/section/left out/old not served: ' || (j->>'ok' = 'true' and j->'photos'->v_s1::text = '["sales/rb/1a.jpg", "sales/rb/1b.jpg"]'::jsonb
    and (select count(*) from jsonb_object_keys(j->'photos')) = 1) || '; ';
  perform public.report_public_photos(tk7, 'rb-net-j', array[v_s1], 'saint-rbclair'); j2 := public.report_public_photos(tk7, 'rb-net-j', array[v_s1], 'Bad Suburb!');
  out := out || 'suburbs looked at, each once, slugs only: ' || ((select suburbs_viewed from public.report_signups where email = 'rb-notfive@example.com') = array['saint-rbclair']) || '; ';
  out := out || 'more than 24 refused: ' || (public.report_public_photos(tk7, 'rb-net-j', array(select gen_random_uuid() from generate_series(1, 25)), '')->>'reason' = 'too_many') || '; ';
  tk2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Unopened', 'email', 'rb-unopened@example.com', 'mobile', '029 9999 9920', 'stamp', good), 'rb-net-k')->>'token';
  out := out || 'not before the link is opened: ' || (public.report_public_photos(tk2, 'rb-net-j', array[v_s1], '')->>'reason' = 'closed' and public.report_public_more(tk2, 'rb-net-j', '{"call":"true"}')->>'reason' = 'closed') || E';\n';

  -- ── more: the address, the timing, "Ask Tim to call me" ──
  select lead_id into v_lid from public.report_signups where email = 'rb-one@example.com';
  ok := true;
  begin perform public.report_public_more(tk1, 'rb-net-l', '{"address":"Rbvale"}'); ok := false; exception when others then ok := ok and sqlerrm like 'Please add your street address%'; end;
  begin perform public.report_public_more(tk1, 'rb-net-l', '{"timing":"never"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Please choose one'; end;
  out := out || 'a part address or an unknown timing refused: ' || ok || '; ';
  j := public.report_public_more(tk1, 'rb-net-l', '{"timing":"year"}');
  out := out || 'timing on a buyer-style lead: in its words, no want made: ' || (j->'more'->>'timing' = 'year' and (select said like '%Thinking of moving: in 6 to 12 months.' from public.leads where id = v_lid)
    and not exists (select 1 from public.crm_profiles where lead_id = v_lid)) || '; ';
  j := public.report_public_more(tk1, 'rb-net-l', '{"address":"12 Rbtest Lane, Rbvale"}');
  select property_id into v_pid from public.leads where id = v_lid;
  out := out || 'an address: a seller lead at a place on Tim''s leads (profile only), them as its owner, the timing on the goal: ' || coalesce((select l.kind = 'seller' and p.profile_only and l.place = '12 Rbtest Lane, Rbvale'
      and (select part from public.lead_people where lead_id = l.id and contact_id = l.contact_id) = 'owner'
      and exists (select 1 from public.crm_property_links x where x.contact_id = l.contact_id and x.property_id = p.id and x.role = 'owner' and x.source = 'lead' and x.is_current)
      and (select property_id = p.id and role = 'owner' from public.person_links where source = 'lead' and source_id = l.id)
      and (select timeframe = '6 to 12 months' and profile_type = 'seller' from public.crm_profiles where lead_id = l.id)
    from public.leads l join public.properties p on p.id = l.property_id where l.id = v_lid), false) || '; ';
  j := public.report_public_more(tk1, 'rb-net-l', '{"address":"14 Rbtest Lane, Rbvale"}');
  out := out || 'a second address: in its words only: ' || ((select property_id from public.leads where id = v_lid) = v_pid and (select said like '%Also gave the address 14 Rbtest Lane, Rbvale.' from public.leads where id = v_lid)) || '; ';
  -- (eighth review) the want's timeframe: the report's own earlier words are changed by a later answer; Tim's own timeframe never is,
  -- even when his words are one of the report's three; a timeframe Tim has left empty is filled
  j := public.report_public_more(tk1, 'rb-net-l', '{"timing":"watching"}');
  out := out || 'a later timing changes the report''s own earlier timeframe (marked as the report''s): ' || (j->>'ok' = 'true'
    and coalesce((select timeframe = 'Keeping an eye on things' and criteria->>'timeframe_by' = 'sales_report' and criteria->>'timeframe' = 'Keeping an eye on things'
      from public.crm_profiles where lead_id = v_lid), false)
    and exists (select 1 from public.qa_answers q where q.source_ref = (select id from public.crm_profiles where lead_id = v_lid) and q.question_key = 'timing' and q.source = 'seller_profile'
      and q.value = to_jsonb('Keeping an eye on things'::text))) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_want(v_lid, '{"timeframe":"6 to 12 months"}');
  perform set_config('request.jwt.claims', '', true);
  out := out || 'Tim sets the timeframe to 6 to 12 months on his want screen (the report''s mark cleared): '
    || coalesce((select timeframe = '6 to 12 months' and criteria->>'timeframe_by' is null from public.crm_profiles where lead_id = v_lid), false) || '; ';
  j := public.report_public_more(tk1, 'rb-net-l', '{"timing":"soon"}');
  out := out || 'then the visitor answers soon: Tim''s 6 to 12 months stays, and so does his timing answer, with soon in the lead''s words: ' || (j->>'ok' = 'true'
    and coalesce((select timeframe = '6 to 12 months' and criteria->>'timeframe_by' is null from public.crm_profiles where lead_id = v_lid), false)
    and exists (select 1 from public.qa_answers q where q.source_ref = (select id from public.crm_profiles where lead_id = v_lid) and q.question_key = 'timing' and q.source = 'seller_profile'
      and q.value = to_jsonb('6 to 12 months'::text))
    and (select said like '%Thinking of moving: in the next 6 months.%' from public.leads where id = v_lid)) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_want(v_lid, '{}');
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk1, 'rb-net-l', '{"timing":"year"}');
  out := out || 'a timeframe Tim has left empty is filled by the next answer: ' || (j->>'ok' = 'true'
    and coalesce((select timeframe = '6 to 12 months' and criteria->>'timeframe_by' = 'sales_report' from public.crm_profiles where lead_id = v_lid), false)) || '; ';
  -- an address that is a property file is never joined
  insert into public.properties (address) values ('16 Rbtest Lane, Rbvale') returning id into v_fid;
  select lead_id into v_lid from public.report_signups where email = 'rb-notfive@example.com';
  j := public.report_public_more(tk7, 'rb-net-l', '{"address":"16 Rbtest Lane, Rbvale"}');
  out := out || 'an address that is a property file: not joined, said for Tim: ' || coalesce((select l.kind = 'buyer' and l.property_id is null and l.said like '%Gave the address 16 Rbtest Lane, Rbvale, already a property file or in Removed, so this lead was not joined to it.'
    from public.leads l where l.id = v_lid), false) || '; ';
  -- an address already on Tim's leads (the place Rbtest One gave): never joined, nobody made its owner, kept in their words
  select lead_id, contact_id into v_lid, v_cid from public.report_signups where email = 'rb-three@example.com';
  select count(*) into v_n from public.crm_property_links where property_id = v_pid;
  j := public.report_public_more(tk6, 'rb-net-l', '{"address":"12 Rbtest Lane, Rbvale"}');
  out := out || 'an address already on Tim''s leads: not joined, no owner made, "already on your leads" for Tim: ' || (coalesce((select l.kind = 'buyer' and l.property_id is null
      and l.said like '%Gave the address 12 Rbtest Lane, Rbvale, already on your leads.' from public.leads l where l.id = v_lid), false)
    and (select count(*) from public.crm_property_links where property_id = v_pid) = v_n and not exists (select 1 from public.crm_property_links where contact_id = v_cid and property_id = v_pid)
    and (select count(*) from public.properties where lower(address) = '12 rbtest lane, rbvale') = 1) || '; ';
  -- Ask Tim to call me: the step due now (Needs you), Tim's email once
  select lead_id into v_lid from public.report_signups where email = 'rb-one@example.com';
  j := public.report_public_more(tk1, 'rb-net-l', '{"call":"true"}');
  out := out || 'call: a step due now on the lead, Tim emailed (once), told a step was made and he has not connected: ' || (j->>'call_new' = 'true' and j->>'tim_email' is not null and j->'person'->>'email' = 'rb-one@example.com'
    and j->'person'->>'step' = 'true' and j->'person'->>'connected' = 'false'
    and exists (select 1 from public.crm_tasks where lead_id = v_lid and done_at is null and due_at <= now() and source = 'sales_report')
    and (select call_asked_at is not null from public.report_signups where email = 'rb-one@example.com')) || '; ';
  perform public.report_public_mailed((j->>'id')::uuid, 'call', null);
  j := public.report_public_more(tk1, 'rb-net-l', '{"call":"true"}');
  out := out || 'asked again: no second email, still one step: ' || (j->>'call_new' is null and (select count(*) from public.crm_tasks where lead_id = v_lid) = 1
    and (select call_mailed_at is not null from public.report_signups where email = 'rb-one@example.com')) || '; ';
  -- Tim's own step, due next week, comes forward and keeps its words
  select lead_id into v_lid from public.report_signups where email = 'rb-four@example.com';
  insert into public.crm_tasks (title, due_at, contact_id, lead_id, source) values ('Rb Tim''s own step', now() + interval '7 days', v_c3, v_lid, 'lead') returning id into v_tid;
  j := public.report_public_more(tk4, 'rb-net-l', '{"call":"true"}');
  out := out || 'Tim''s own step comes forward, his words kept: ' || (coalesce((select due_at <= now() and title = 'Rb Tim''s own step' from public.crm_tasks where id = v_tid), false)
    and (select count(*) from public.crm_tasks where lead_id = v_lid) = 1) || '; ';
  -- Needs you lists it: agent_leads shows the step due and where the lead came from
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_leads();
  out := out || 'agent_leads: came_from and the step due: ' || coalesce((select e->>'came_from' = 'Dunedin sales report, online' and (e->'step'->>'due_at')::timestamptz <= now()
    from jsonb_array_elements(j) e where e->>'id' = v_lid::text), false) || '; ';
  j := public.agent_report_signups(v_lid);
  out := out || 'agent_report_signups: the lead''s two sign-ups with what Tim needs: ' || (jsonb_array_length(j) = 2 and (j->0) ?& array['via', 'tag', 'consent', 'consent_words', 'suburbs_viewed', 'call_asked_at', 'opened_at']) || '; ';
  perform set_config('request.jwt.claims', '', true);
  ok := false; begin perform public.agent_report_signups(v_lid); exception when others then ok := sqlerrm = 'Agent only'; end;
  out := out || 'and nobody else: ' || ok || '; ';
  -- the optional steps' limit: 20 a link an hour
  for v_n in 1 .. 21 loop j := public.report_public_more(tk6, 'rb-net-m', '{}'); end loop;
  out := out || 'the optional steps: 20 a link an hour, then busy: ' || (j->>'ok' = 'false' and j->>'reason' = 'busy_network') || '; ';
  -- ── the market update: only their own yes on the report (with their link's token); never from the form's tick or an open ──
  delete from public.offer_hits where kind = 'report_send';
  select * into v_r from public.report_signups where email = 'rb-two-old@example.com';
  tk2 := public.report_token(v_r.id);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Two', 'email', 'rb-two-old@example.com', 'mobile', '029 9999 9902', 'stamp', good, 'wants', 'true'), 'rb-net-n');
  select * into v_r from public.report_signups where email = 'rb-two-old@example.com';
  out := out || 'a tick on a repeat sign-up after opening: the link sent again, nothing on the sign-up or the person changes: ' || (j->>'send' = 'true' and not v_r.wants_update and not v_r.consent
    and v_r.consent_at is null and (select marketing_consent from public.crm_contacts where id = v_c1) = 'unknown') || '; ';
  perform public.report_public_report(tk2, 'rb-net-n');
  out := out || 'opening the report again gives no consent: ' || ((select marketing_consent from public.crm_contacts where id = v_c1) = 'unknown'
    and (select not consent from public.report_signups where id = v_r.id)) || '; ';
  j := public.report_public_more(tk2, 'rb-net-n', '{"consent":"true"}');
  select * into v_r from public.report_signups where id = v_r.id;
  out := out || 'their yes on the report: opted in, with the time and the exact words shown: ' || (j->>'ok' = 'true' and j->'more'->>'consent' = 'true' and v_r.consent
    and v_r.consent_words = 'Yes, send me Tim''s monthly Dunedin market update. By email, once a month. Unsubscribe any time.' and v_r.consent_at is not null
    and coalesce((select c.marketing_consent = 'opted_in' and c.consent_source = 'Dunedin sales report' and c.consent_at = v_r.consent_at from public.crm_contacts c where c.id = v_c1), false)
    and (select said like '%Said yes to your monthly market update.' from public.leads where id = v_r.lead_id)) || '; ';
  v_x := v_r.consent_at::text;
  j := public.report_public_more(tk2, 'rb-net-n', '{"consent":"true"}');
  out := out || 'a second yes changes nothing: ' || ((select consent_at::text from public.report_signups where id = v_r.id) = v_x
    and (select (length(said) - length(replace(said, 'Said yes', ''))) / length('Said yes') from public.leads where id = v_r.lead_id) = 1) || '; ';
  -- (third review) an address on a lead already connected (Rbtest Two was a contact, so connected at once): the lead stays as Tim has it
  j := public.report_public_more(tk2, 'rb-net-n', '{"address":"24 Rbtest Lane, Rbvale"}');
  out := out || 'an address on a lead already connected: not reshaped, no place made, the address in their words: ' || (coalesce((select l.kind = 'buyer' and l.property_id is null and l.place = ''
      and l.connected_at is not null and l.said like '%Their address: 24 Rbtest Lane, Rbvale.%' from public.leads l where l.id = v_r.lead_id), false)
    and not exists (select 1 from public.properties where lower(address) like '24 rbtest lane%') and not exists (select 1 from public.crm_property_links where contact_id = v_c1)) || '; ';
  -- (fourth review) a call on a lead Tim has connected with: Tim's email is told so
  j := public.report_public_more(tk2, 'rb-net-n', '{"call":"true"}');
  out := out || 'a call on a lead already connected: a step, and Tim told he has connected: ' || (j->>'call_new' = 'true' and j->'person'->>'step' = 'true' and j->'person'->>'connected' = 'true') || '; ';
  -- someone who opted out, and someone marked do not contact: never changed, a line in the lead's notes for Tim
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Six', 'Rbtest Six', 'contact', 'opted_out') returning id into v_c6;
  perform public.lead_method(v_c6, 'email', 'rb-six@example.com', null, 'given', null, null);
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent, status) values ('person', 'Rbtest Seven', 'Rbtest Seven', 'contact', 'unknown', 'do_not_contact') returning id into v_c7;
  perform public.lead_method(v_c7, 'email', 'rb-seven@example.com', null, 'given', null, null);
  tk8 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Six', 'email', 'rb-six@example.com', 'mobile', '029 9999 9932', 'stamp', good, 'wants', 'true'), 'rb-net-n')->>'token';
  tk9 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Seven', 'email', 'rb-seven@example.com', 'mobile', '029 9999 9933', 'stamp', good, 'wants', 'true'), 'rb-net-n')->>'token';
  perform public.report_public_report(tk8, 'rb-net-n'); perform public.report_public_report(tk9, 'rb-net-n');
  perform public.report_public_more(tk8, 'rb-net-n', '{"consent":"true"}'); perform public.report_public_more(tk9, 'rb-net-n', '{"consent":"true"}');
  out := out || 'an opt-out is never changed, a line for Tim, their yes kept on the sign-up: ' || coalesce((select c.marketing_consent = 'opted_out' and s.consent
      and l.notes like '%said "Yes, send me Tim''s monthly Dunedin market update%but they had opted out before%'
    from public.report_signups s join public.crm_contacts c on c.id = s.contact_id join public.leads l on l.id = s.lead_id where s.email = 'rb-six@example.com' and c.id = v_c6), false) || '; ';
  out := out || 'do not contact is never touched, a line for Tim: ' || coalesce((select c.marketing_consent = 'unknown' and c.status = 'do_not_contact' and c.consent_at is null and l.notes like '%marked do not contact, so nothing was changed. Check who is using this email.%'
    from public.report_signups s join public.crm_contacts c on c.id = s.contact_id join public.leads l on l.id = s.lead_id where s.email = 'rb-seven@example.com' and c.id = v_c7), false) || '; ';
  perform public.report_public_more(tk8, 'rb-net-n', '{"consent":"true"}'); perform public.report_public_report(tk8, 'rb-net-n');
  out := out || 'the line is written once: ' || ((select (length(l.notes) - length(replace(l.notes, 'had opted out before', ''))) / length('had opted out before') from public.leads l join public.report_signups s on s.lead_id = l.id where s.email = 'rb-six@example.com') = 1) || E';\n';

  -- ── (third review) the yes and the owner link go to the sign-up's own proven person, never to whoever Tim makes the one to connect
  --    with first; once that person is off the lead or archived, no one is changed and Tim gets a line in the lead's notes ──
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Nine', 'email', 'rb-nine@example.com', 'mobile', '029 9999 9961', 'stamp', good), 'rb-net-w1')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w1'); select * into v_r from public.report_signups where email = 'rb-nine@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Partner', 'Rbtest Partner', 'lead', 'unknown') returning id into v_c9;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_people_add(v_lid, jsonb_build_object('contact_id', v_c9, 'part', 'co_buyer', 'connect_first', true));
  perform set_config('request.jwt.claims', '', true);
  update public.leads set place = 'Rb Tim''s own words' where id = v_lid;
  out := out || 'Tim makes a second person the one to connect with first: ' || ((select contact_id from public.leads where id = v_lid) = v_c9 and (select connected_at is null from public.leads where id = v_lid)) || '; ';
  j := public.report_public_more(tk10, 'rb-net-w1', '{"consent":"true","address":"22 Rbtest Lane, Rbvale","timing":"soon"}');
  out := out || 'then their yes: the second person''s marketing consent unchanged, the sign-up''s own person opted in: ' || (j->>'ok' = 'true'
    and coalesce((select marketing_consent = 'unknown' and consent_at is null and consent_source is null from public.crm_contacts where id = v_c9), false)
    and coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = v_cid), false)) || '; ';
  out := out || 'and their address: the sign-up''s own person its owner, never the second person; Tim''s own place words kept: ' || coalesce((select l.kind = 'seller' and l.property_id is not null
      and l.place = 'Rb Tim''s own words' and (select part from public.lead_people where lead_id = l.id and contact_id = v_cid) = 'owner'
      and (select part from public.lead_people where lead_id = l.id and contact_id = v_c9) = 'co_buyer'
      and exists (select 1 from public.crm_property_links x where x.contact_id = v_cid and x.property_id = l.property_id and x.role = 'owner')
      and not exists (select 1 from public.crm_property_links x where x.contact_id = v_c9)
      and (select role is distinct from 'owner' and contact_id = v_c9 from public.person_links where source = 'lead' and source_id = l.id)
    from public.leads l where l.id = v_lid), false) || '; ';
  -- (fourth review) and their timing: the goal's want (and so the timing answer qa_from_profile makes from it) is the sign-up's own
  -- person's, never the second person's
  out := out || 'and their timing: the want and the timing answer are the sign-up''s own person''s, and the second person gets no want and no timing answer: '
    || (coalesce((select contact_id = v_cid and timeframe = 'Next 6 months' from public.crm_profiles where lead_id = v_lid), false)
      and exists (select 1 from public.qa_answers where question_key = 'timing' and contact_id = v_cid and source = 'seller_profile')
      and not exists (select 1 from public.crm_profiles where contact_id = v_c9) and not exists (select 1 from public.qa_answers where contact_id = v_c9)
      and (select said like '%Thinking of moving: in the next 6 months.%' from public.leads where id = v_lid)) || '; ';
  -- (fourth review) a want Tim already put on the goal for the second person: never changed by the sign-up's timing, which stays in the
  -- lead's words
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Thirteen', 'email', 'rb-thirteen@example.com', 'mobile', '029 9999 9966', 'stamp', good), 'rb-net-w4')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w4'); select * into v_r from public.report_signups where email = 'rb-thirteen@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Partnerthree', 'Rbtest Partnerthree', 'lead', 'unknown') returning id into v_c11;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_people_add(v_lid, jsonb_build_object('contact_id', v_c11, 'part', 'co_buyer', 'connect_first', true));
  perform set_config('request.jwt.claims', '', true);
  insert into public.crm_profiles (contact_id, profile_type, source, lead_id) values (v_c11, 'seller', 'lead', v_lid);
  j := public.report_public_more(tk10, 'rb-net-w4', '{"address":"30 Rbtest Lane, Rbvale","timing":"year"}');
  out := out || 'a want on the goal that is the second person''s: not changed, no timing answer for them, the timing in the lead''s words: ' || (j->>'ok' = 'true'
    and coalesce((select contact_id = v_c11 and timeframe is null from public.crm_profiles where lead_id = v_lid), false)
    and not exists (select 1 from public.qa_answers where contact_id = v_c11 and question_key = 'timing')
    and not exists (select 1 from public.qa_answers where contact_id = v_cid and question_key = 'timing')
    and (select kind = 'seller' and said like '%Thinking of moving: in 6 to 12 months.%' from public.leads where id = v_lid)) || '; ';
  -- (fourth review) a seller lead Tim has connected with (or made a file, or closed): the timing in the lead's words only, no want made
  update public.leads set connected_at = now() where id = (select lead_id from public.report_signups where email = 'rb-nine@example.com');
  delete from public.crm_profiles where lead_id = (select lead_id from public.report_signups where email = 'rb-nine@example.com');
  delete from public.qa_answers where source = 'seller_profile' and contact_id = (select contact_id from public.report_signups where email = 'rb-nine@example.com');
  j := public.report_public_more(public.report_token((select id from public.report_signups where email = 'rb-nine@example.com')), 'rb-net-w1', '{"timing":"watching"}');
  out := out || 'a seller lead Tim has connected with: the timing in its words, no want and no timing answer made: ' || (j->>'ok' = 'true'
    and not exists (select 1 from public.crm_profiles p join public.report_signups s on s.lead_id = p.lead_id where s.email = 'rb-nine@example.com')
    and not exists (select 1 from public.qa_answers q join public.report_signups s on s.contact_id = q.contact_id where s.email = 'rb-nine@example.com' and q.question_key = 'timing')
    and (select l.said like '%Thinking of moving: just keeping an eye on things.%' from public.leads l join public.report_signups s on s.lead_id = l.id where s.email = 'rb-nine@example.com')) || '; ';
  -- the sign-up's own person taken off the lead by Tim
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Ten', 'email', 'rb-ten@example.com', 'mobile', '029 9999 9962', 'stamp', good), 'rb-net-w2')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w2'); select * into v_r from public.report_signups where email = 'rb-ten@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Partnertwo', 'Rbtest Partnertwo', 'lead', 'unknown') returning id into v_c9;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_people_add(v_lid, jsonb_build_object('contact_id', v_c9, 'part', 'co_buyer', 'connect_first', true));
  perform public.agent_lead_people_set(v_lid, v_cid, '{"remove":true}');
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk10, 'rb-net-w2', '{"consent":"true","address":"26 Rbtest Lane, Rbvale"}');
  out := out || 'their own person off the lead: no one''s consent or ownership changed, the lead not reshaped, two lines for Tim: ' || (j->>'ok' = 'true'
    and (select marketing_consent from public.crm_contacts where id = v_c9) = 'unknown' and (select marketing_consent from public.crm_contacts where id = v_cid) = 'unknown'
    and (select consent from public.report_signups where id = v_r.id)
    and coalesce((select l.kind = 'buyer' and l.property_id is null and l.said like '%Their address: 26 Rbtest Lane, Rbvale.%'
      and l.notes like '%but they are no longer one of the people on this lead, so no one was changed. Check with them.%'
      and l.notes like '%gave the address 26 Rbtest Lane, Rbvale, but they are no longer one of the people on this lead, so no one was made its owner.%'
      from public.leads l where l.id = v_lid), false)
    and not exists (select 1 from public.properties where lower(address) like '26 rbtest lane%') and not exists (select 1 from public.crm_property_links where contact_id in (v_c9, v_cid))) || '; ';
  -- the sign-up's own person archived by hand (no join, so no pointer to a kept record); (fifth review) even with someone else on the lead
  -- who holds the same email (a household sharing one), no one is changed
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Eleven', 'email', 'rb-eleven@example.com', 'mobile', '029 9999 9964', 'stamp', good), 'rb-net-w3')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w3'); select * into v_r from public.report_signups where email = 'rb-eleven@example.com';
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Houseeleven', 'Rbtest Houseeleven', 'lead', 'unknown') returning id into v_c12;
  perform public.lead_method(v_c12, 'email', 'rb-eleven@example.com', null, 'given', null, null);
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_people_add(v_r.lead_id, jsonb_build_object('contact_id', v_c12, 'part', 'co_buyer', 'connect_first', true));
  perform set_config('request.jwt.claims', '', true);
  update public.crm_contacts set archived_at = now() where id = v_r.contact_id;
  j := public.report_public_more(tk10, 'rb-net-w3', '{"consent":"true"}');
  out := out || 'their own person archived by hand: not changed, nor the other person on the lead with the same email, a line for Tim: ' || (j->>'ok' = 'true'
    and (select marketing_consent from public.crm_contacts where id = v_r.contact_id) = 'unknown'
    and (select marketing_consent = 'unknown' and consent_at is null from public.crm_contacts where id = v_c12)
    and (select contact_id = v_c12 from public.leads where id = v_r.lead_id)
    and (select notes like '%but their record was joined or removed, so no one was changed. Check with them.%' from public.leads where id = v_r.lead_id)
    and (select contact_id from public.report_signups where id = v_r.id) = v_r.contact_id) || '; ';
  -- (fourth review) before the person is marked opted in: their email unsubscribed or bounced before, or their record not active, means
  -- no one is changed (the yes kept on the sign-up, a line for Tim)
  -- (fifth review) the email unsubscribed or bounced on ANY record that has it (not only theirs), or no longer on their record, also
  -- means no one is changed; a record not active (deceased, say) asks Tim to check who is using the email, not to check with them
  foreach v_x in array array['optout', 'bounce', 'inactive', 'deceased', 'elseout', 'elsebounce', 'gone'] loop
    tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Fifteen' || v_x, 'email', 'rb-fifteen-' || v_x || '@example.com', 'mobile', '029 9999 9967', 'stamp', good), 'rb-net-x-' || v_x)->>'token';
    perform public.report_public_report(tk10, 'rb-net-x-' || v_x); select * into v_r from public.report_signups where email = 'rb-fifteen-' || v_x || '@example.com';
    v_c13 := null;
    if v_x = 'optout' then update public.crm_contact_methods set opted_out_at = now() where contact_id = v_r.contact_id and kind = 'email';
    elsif v_x = 'bounce' then update public.crm_contact_methods set bounced_at = now() where contact_id = v_r.contact_id and kind = 'email';
    elsif v_x in ('inactive', 'deceased') then update public.crm_contacts set status = v_x where id = v_r.contact_id;
    elsif v_x in ('elseout', 'elsebounce') then
      -- another record holds the same email, unsubscribed or bounced there (theirs is clean)
      insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Elsewhere', 'Rbtest Elsewhere', 'contact', 'unknown') returning id into v_c13;
      perform public.lead_method(v_c13, 'email', v_r.email, null, 'given', null, null);
      update public.crm_contact_methods set opted_out_at = case when v_x = 'elseout' then now() end, bounced_at = case when v_x = 'elsebounce' then now() end
       where contact_id = v_c13 and kind = 'email';
    else delete from public.crm_contact_methods where contact_id = v_r.contact_id and kind = 'email';   -- Tim took the email off their record
    end if;
    j := public.report_public_more(tk10, 'rb-net-x-' || v_x, '{"consent":"true"}');
    ok := j->>'ok' = 'true' and (select marketing_consent = 'unknown' and consent_at is null from public.crm_contacts where id = v_r.contact_id)
      and (select consent from public.report_signups where id = v_r.id)
      and (v_c13 is null or (select marketing_consent = 'unknown' from public.crm_contacts where id = v_c13))
      and (select notes like '%' || case when v_x in ('optout', 'elseout') then 'but their email was unsubscribed before, so nothing was changed. Check with them.'
             when v_x in ('bounce', 'elsebounce') then 'but emails to them have bounced before, so nothing was changed. Check with them.'
             when v_x = 'gone' then 'but their email is no longer on their record, so nothing was changed. Check who is using this email.'
             else 'but their record is marked ' || v_x || ', so nothing was changed. Check who is using this email.' end || '%'
           and notes not like '%' || v_x || ', so nothing was changed. Check with them.%'
           from public.leads where id = v_r.lead_id);
    out := out || 'their ' || case v_x when 'optout' then 'email unsubscribed before' when 'bounce' then 'email bounced before' when 'elseout' then 'email unsubscribed on another record'
        when 'elsebounce' then 'email bounced on another record' when 'gone' then 'email no longer on their record' else 'record marked ' || v_x end
      || ': not opted in, a line for Tim: ' || coalesce(ok, false) || '; ';
  end loop;
  -- (fourth review) Tim's own "Same person" first (it archives the sign-up's person and keeps the other record, which gets the email),
  -- then their yes, address and timing: all on the kept record, and the sign-up points at it from then on
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Fourteen', 'Rbtest Fourteen', 'lead', 'unknown') returning id into v_k;
  perform public.lead_method(v_k, 'email', 'rb-fourteen-own@example.com', null, 'given', null, null);
  perform public.lead_method(v_k, 'phone', '029 9999 9968', null, 'given', null, null);
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Fourteen', 'email', 'rb-fourteen-new@example.com', 'mobile', '029 9999 9968', 'stamp', good), 'rb-net-w5')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w5'); select * into v_r from public.report_signups where email = 'rb-fourteen-new@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = v_lid), true);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'Tim joins the sign-up''s person to the record he had: that person archived, the lead on the kept record, not connected: ' || (v_cid <> v_k
    and (select archived_at is not null from public.crm_contacts where id = v_cid) and (select contact_id = v_k and connected_at is null from public.leads where id = v_lid)) || '; ';
  j := public.report_public_more(tk10, 'rb-net-w5', '{"consent":"true","address":"32 Rbtest Lane, Rbvale","timing":"soon"}');
  out := out || 'then their yes, address and timing land on the kept record, the sign-up points at it, no untrue line for Tim: ' || (j->>'ok' = 'true'
    and (select contact_id from public.report_signups where id = v_r.id) = v_k
    and coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = v_k), false)
    and (select marketing_consent from public.crm_contacts where id = v_cid) = 'unknown'
    and coalesce((select l.kind = 'seller' and l.property_id is not null and coalesce(l.notes, '') = '' and (select part from public.lead_people where lead_id = l.id and contact_id = v_k) = 'owner'
      and exists (select 1 from public.crm_property_links x where x.contact_id = v_k and x.property_id = l.property_id and x.role = 'owner' and x.is_current)
      and (select role = 'owner' and contact_id = v_k from public.person_links where source = 'lead' and source_id = l.id)
      from public.leads l where l.id = v_lid), false)
    and not exists (select 1 from public.crm_property_links where contact_id = v_cid)
    and coalesce((select contact_id = v_k and timeframe = 'Next 6 months' from public.crm_profiles where lead_id = v_lid), false)
    and exists (select 1 from public.qa_answers where contact_id = v_k and question_key = 'timing') and not exists (select 1 from public.qa_answers where contact_id = v_cid)) || E';\n';
  -- (fifth review) a shared household email: after Tim's "Same person", the yes follows the join's own pointer (joined_to) to the record
  -- it kept, never a second person on the lead who also holds the email, even the one Tim marks to connect with first
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Seventeen', 'Rbtest Seventeen', 'lead', 'unknown') returning id into v_k;
  perform public.lead_method(v_k, 'email', 'rb-seventeen-own@example.com', null, 'given', null, null);
  perform public.lead_method(v_k, 'phone', '029 9999 9969', null, 'given', null, null);
  tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Seventeen', 'email', 'rb-seventeen-home@example.com', 'mobile', '029 9999 9969', 'stamp', good), 'rb-net-w6')->>'token';
  perform public.report_public_report(tk10, 'rb-net-w6'); select * into v_r from public.report_signups where email = 'rb-seventeen-home@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Housemate', 'Rbtest Housemate', 'lead', 'unknown') returning id into v_c12;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = v_lid), true);
  perform public.agent_lead_people_add(v_lid, jsonb_build_object('contact_id', v_c12, 'part', 'co_buyer', 'connect_first', true));
  perform set_config('request.jwt.claims', '', true);
  perform public.lead_method(v_c12, 'email', 'rb-seventeen-home@example.com', null, 'given', null, null);   -- the household's one email, on the partner too
  out := out || 'a household: the sign-up''s person joined to the record Tim had (its pointer written), a partner who is connect-first holds the same email: '
    || ((select archived_at is not null and custom->>'joined_to' = v_k::text from public.crm_contacts where id = v_cid)
      and (select contact_id = v_c12 from public.leads where id = v_lid)
      and (select count(*) from public.lead_people y join public.crm_contact_methods m on m.contact_id = y.contact_id
           where y.lead_id = v_lid and m.kind = 'email' and m.value_norm = 'rb-seventeen-home@example.com') = 2) || '; ';
  j := public.report_public_more(tk10, 'rb-net-w6', '{"consent":"true"}');
  out := out || 'then their yes: on the record the join kept, never the connect-first partner with the same email: ' || (j->>'ok' = 'true'
    and (select contact_id from public.report_signups where id = v_r.id) = v_k
    and coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = v_k), false)
    and coalesce((select marketing_consent = 'unknown' and consent_at is null from public.crm_contacts where id = v_c12), false)
    and (select marketing_consent from public.crm_contacts where id = v_cid) = 'unknown'
    and (select coalesce(notes, '') = '' from public.leads where id = v_lid)) || E';\n';
  -- (sixth review) the yes follows the join's pointer (custom joined_to, at most 5 joins) to the record kept. Each case starts with
  -- Tim's real "Same person" on the sign-up's question (the sign-up's person joined to the record he had), then:
  --   twice: a second real "Same person" (on a question put on the lead's own row, as a second one would be): the yes lands on the last
  --     record kept, the sign-up repointed there
  --   five, six: five or six joins in a row (those after the first written by hand, as lead_person_join writes them, the last record on
  --     the lead with the email): five land on the last record; six stop after 5, no one changed, a line for Tim
  --   loop: the record kept points back at the first (by hand; no join makes one): no one changed, a line for Tim
  --   inactive: the record kept is marked inactive: no one changed, the sign-up repointed there, "Check who is using this email."
  foreach v_x in array array['twice', 'five', 'six', 'loop', 'inactive'] loop
    v_n := array_position(array['twice', 'five', 'six', 'loop', 'inactive'], v_x);
    insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Eighteen' || v_x, 'Rbtest Eighteen' || v_x, 'lead', 'unknown') returning id into v_k;
    perform public.lead_method(v_k, 'email', 'rb-eighteen-own-' || v_x || '@example.com', null, 'given', null, null);
    perform public.lead_method(v_k, 'phone', '029 9999 997' || v_n, null, 'given', null, null);
    tk10 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Eighteen' || v_x, 'email', 'rb-eighteen-' || v_x || '@example.com', 'mobile', '029 9999 997' || v_n, 'stamp', good), 'rb-net-w7-' || v_x)->>'token';
    perform public.report_public_report(tk10, 'rb-net-w7-' || v_x); select * into v_r from public.report_signups where email = 'rb-eighteen-' || v_x || '@example.com';
    v_lid := v_r.lead_id; v_cid := v_r.contact_id; v_ks := array[v_k];
    perform set_config('request.jwt.claims', agent, true);
    perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = v_lid), true);
    if v_x = 'twice' then
      insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Eighteensecond', 'Rbtest Eighteensecond', 'lead', 'unknown') returning id into v_c13;
      update public.person_links set doubt = 'Rbtest second question', doubt_contact_id = v_c13 where source = 'lead' and source_id = v_lid;
      perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = v_lid), true);
      v_ks := v_ks || v_c13;
    end if;
    perform set_config('request.jwt.claims', '', true);
    if v_x in ('five', 'six') then
      for v_m in 2 .. case v_x when 'five' then 5 else 6 end loop
        insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Eighteen' || v_x || v_m, 'Rbtest Eighteen' || v_x || v_m, 'lead', 'unknown') returning id into v_c13;
        update public.crm_contacts set archived_at = now(), status = 'archived', custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', v_c13) where id = v_ks[array_length(v_ks, 1)];
        v_ks := v_ks || v_c13;
      end loop;
      perform public.lead_people_put(v_lid, v_c13, 'co_buyer', false);
      perform public.lead_method(v_c13, 'email', v_r.email, null, 'given', null, null);
    elsif v_x = 'loop' then
      update public.crm_contacts set archived_at = now(), status = 'archived', custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', v_cid) where id = v_k;
    elsif v_x = 'inactive' then
      update public.crm_contacts set status = 'inactive' where id = v_k;
    end if;
    v_c13 := v_ks[array_length(v_ks, 1)];   -- the last record kept
    ok := (select archived_at is not null and custom->>'joined_to' = v_k::text from public.crm_contacts where id = v_cid)
      and (v_x <> 'twice' or (select archived_at is not null and custom->>'joined_to' = v_c13::text from public.crm_contacts where id = v_k))
      and exists (select 1 from public.lead_people y join public.crm_contact_methods m on m.contact_id = y.contact_id where y.lead_id = v_lid and y.contact_id = v_c13 and m.kind = 'email' and m.value_norm = v_r.email);
    j := public.report_public_more(tk10, 'rb-net-w7-' || v_x, '{"consent":"true"}');
    ok := ok and j->>'ok' = 'true' and (select consent from public.report_signups where id = v_r.id)
      and (select count(*) from public.crm_contacts where id = any(v_ks || v_cid) and marketing_consent = 'opted_in') = case when v_x in ('twice', 'five') then 1 else 0 end
      and case when v_x in ('twice', 'five') then (select contact_id from public.report_signups where id = v_r.id) = v_c13
          and coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = v_c13), false)
          and (select coalesce(notes, '') = '' from public.leads where id = v_lid)
        when v_x = 'inactive' then (select contact_id from public.report_signups where id = v_r.id) = v_k
          and (select notes like '%but their record is marked inactive, so nothing was changed. Check who is using this email.%' from public.leads where id = v_lid)
        else (select contact_id from public.report_signups where id = v_r.id) = v_cid
          and (select notes like '%but their record was joined or removed, so no one was changed. Check with them.%' from public.leads where id = v_lid) end;
    out := out || case v_x when 'twice' then 'two joins in a row: the yes on the last record kept, the sign-up repointed there'
        when 'five' then 'five joins in a row: the yes on the last record kept, the sign-up repointed there'
        when 'six' then 'six joins in a row: stops after 5, no one changed, a line for Tim'
        when 'loop' then 'a join pointer that loops back: no one changed, a line for Tim'
        else 'the record kept marked inactive: no one changed, the sign-up repointed there, Tim asked to check who is using the email' end
      || ': ' || coalesce(ok, false) || '; ';
  end loop;
  out := out || E'\n';
  -- (seventh review) how the definitions in this database take their locks. A TEXT CHECK ONLY: it shows the statements are written
  -- the new way, not that they never deadlock. The proof that neither the visitor nor Tim is stopped by a deadlock is
  -- tests/sales-report-race.js (two real sessions on the local stand-in, against each of Tim's taps, both orders). The new way: after
  -- the sign-up's own row, report_public_more takes every row of Tim's records it changes inside one block, each "nowait", the block
  -- catching lock_not_available (and so letting go of all it took) and trying again after a pause, "busy" after the last try; its only
  -- other row locks come after that block, on rows it already holds. report_public_report runs report_signup_join inside such a
  -- block, and the join takes the person, the email's row and their open sales report lead "nowait" before it changes anything of Tim's.
  out := out || 'report_public_more: the sign-up, then Tim''s rows all "nowait" in one block that tries again, then only rows it holds: '
    || coalesce((select (select count(*) from regexp_matches(split_part(prosrc, 'for i in 1 .. 8 loop', 1), 'for (update|no key update|key share|share)( of [a-z]+)?( nowait)?;', 'g')) = 1
        and position('select * into s from public.report_signups where id = s.id for update;' in split_part(prosrc, 'for i in 1 .. 8 loop', 1)) > 0
        and (select count(*) from regexp_matches(split_part(split_part(prosrc, 'for i in 1 .. 8 loop', 2), 'exception when lock_not_available', 1), 'for (no key update|key share)( of [a-z]+)? nowait;', 'g')) = 9
        and (select count(*) from regexp_matches(split_part(split_part(prosrc, 'for i in 1 .. 8 loop', 2), 'exception when lock_not_available', 1), 'for (update|no key update|key share|share)( of [a-z]+)?;', 'g')) = 0
        and position('pg_try_advisory_xact_lock(hashtext(''lw1-address:''' in split_part(split_part(prosrc, 'for i in 1 .. 8 loop', 2), 'exception when lock_not_available', 1)) > 0
        and (select count(*) from regexp_matches(split_part(prosrc, 'exception when lock_not_available', 2), 'for (update|no key update|key share|share)( of [a-z]+)?( nowait)?;', 'g')) = 2
        and (select count(*) from regexp_matches(split_part(prosrc, 'exception when lock_not_available', 2), 'for no key update;   -- \(seventh review\) already held', 'g')) = 2
        and position('''reason'', ''busy''' in split_part(prosrc, 'exception when lock_not_available', 2)) > 0 and position('pg_sleep(' in prosrc) > 0
      from pg_proc where oid = 'public.report_public_more(text,text,jsonb)'::regprocedure), false)
    || '; report_public_report runs the join in such a block: '
    || coalesce((select position('perform public.report_signup_join(s.id);' in split_part(split_part(prosrc, 'for i in 1 .. 8 loop', 2), 'exception when lock_not_available', 1)) > 0
        and position('''reason'', ''busy''' in split_part(prosrc, 'exception when lock_not_available', 2)) > 0
      from pg_proc where oid = 'public.report_public_report(text,text)'::regprocedure), false)
    || '; the join takes Tim''s rows "nowait" before changing any: '
    || coalesce((select (select count(*) from regexp_matches(split_part(prosrc, 'perform public.lead_method(', 1), 'for (no key update|update) nowait;', 'g')) = 3
        and (select count(*) from regexp_matches(prosrc, 'for (update|no key update|key share|share)( of [a-z]+)?( nowait)?;', 'g')) = 4
        and position('from public.report_signups where id = p_id for update;' in prosrc) > 0
      from pg_proc where oid = 'public.report_signup_join(uuid)'::regprocedure), false) || E';\n';

  -- ── a sign-up that shares a mobile and name with someone on record: everything goes on the NEW person; the other record gets nothing
  --    until Tim's own "Same person" (the existing one-tap flow) joins them ──
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Eight', 'Rbtest Eight', 'contact', 'unknown') returning id into v_c8;
  perform public.lead_method(v_c8, 'email', 'rb-eight-own@example.com', null, 'given', null, null);
  perform public.lead_method(v_c8, 'phone', '029 9999 9908', null, 'given', null, null);
  select count(*) into v_n from public.crm_contact_methods where contact_id = v_c8;
  tk8 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Eight', 'email', 'rb-eight-new@example.com', 'mobile', '029 9999 9908', 'stamp', good, 'wants', 'true'), 'rb-net-o')->>'token';
  perform public.report_public_report(tk8, 'rb-net-o'); select * into v_r from public.report_signups where email = 'rb-eight-new@example.com';
  v_lid := v_r.lead_id; v_cid := v_r.contact_id;
  j := public.report_public_more(tk8, 'rb-net-o', '{"address":"20 Rbtest Lane, Rbvale","timing":"soon","consent":"true","call":"true"}');
  out := out || 'the address, timing, yes and call all on the new person: ' || (v_cid <> v_c8 and j->>'call_new' = 'true'
    and coalesce((select l.kind = 'seller' and l.contact_id = v_cid and l.connected_at is null from public.leads l where l.id = v_lid), false)
    and exists (select 1 from public.crm_property_links x join public.leads l on l.property_id = x.property_id where l.id = v_lid and x.contact_id = v_cid and x.role = 'owner')
    and (select contact_id from public.crm_profiles where lead_id = v_lid) = v_cid
    and (select marketing_consent from public.crm_contacts where id = v_cid) = 'opted_in'
    and exists (select 1 from public.crm_tasks where lead_id = v_lid and contact_id = v_cid and done_at is null)) || '; ';
  out := out || 'and nothing written to the record with that mobile (no email, owner link, want, consent, step or connected mark): '
    || ((select count(*) from public.crm_contact_methods where contact_id = v_c8) = v_n
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c8 and value_norm = 'rb-eight-new@example.com')
    and not exists (select 1 from public.crm_property_links where contact_id = v_c8) and not exists (select 1 from public.crm_profiles where contact_id = v_c8)
    and not exists (select 1 from public.crm_tasks where contact_id = v_c8) and not exists (select 1 from public.leads where contact_id = v_c8)
    and (select marketing_consent from public.crm_contacts where id = v_c8) = 'unknown') || '; ';
  -- Tim's "Same person" on the lead's question: the existing flow joins them in one tap
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = v_lid), true);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'Tim''s "Same person" joins them in one tap: the lead on the record he had, with the new email: ' || ((select contact_id from public.leads where id = v_lid) = v_c8
    and exists (select 1 from public.crm_contact_methods where contact_id = v_c8 and value_norm = 'rb-eight-new@example.com')
    and coalesce((select doubt is null and matched_by = 'tim' from public.person_links where source = 'lead' and source_id = v_lid), false)) || '; ';
  -- "Ask Tim to call me" on a lead Tim has closed: no step made, Tim's email still goes
  tk3 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Closed', 'email', 'rb-closed@example.com', 'mobile', '029 9999 9934', 'stamp', good), 'rb-net-o')->>'token';
  perform public.report_public_report(tk3, 'rb-net-o'); select lead_id into v_lid from public.report_signups where email = 'rb-closed@example.com';
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = v_lid;
  j := public.report_public_more(tk3, 'rb-net-o', '{"call":"true"}');
  out := out || 'a call asked on a closed lead: no step, Tim still emailed and told no step was made: ' || (j->>'call_new' = 'true' and j->>'tim_email' is not null and j->'person'->>'step' = 'false'
    and not exists (select 1 from public.crm_tasks where lead_id = v_lid) and (select said like '%Asked Tim to call them.' from public.leads where id = v_lid)) || E';\n';

  -- ── a lead that is gone (as its delete would leave the sign-up): never made again, the sign-up marked dismissed, the steps off ──
  select * into v_r from public.report_signups where email = 'rb-four-b@example.com';
  select count(*) into v_n from public.leads;
  update public.report_signups set lead_id = null where id = v_r.id;
  j := public.report_public_report(tk5, 'rb-net-q');
  out := out || 'a lead that is gone: not made again, the sign-up dismissed, the optional steps off: ' || (j->>'ok' = 'true' and (select count(*) from public.leads) = v_n
    and (select dismissed_at is not null and lead_id is null from public.report_signups where id = v_r.id) and j->'more'->>'off' = 'true'
    and public.report_public_more(tk5, 'rb-net-q', '{"call":"true"}')->>'reason' = 'closed') || E';\n';

  -- ── the cleanup: a sign-up never opened goes 30 days after its last email; one emailed again lately, or opened, stays ──
  tk2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Old', 'email', 'rb-old@example.com', 'mobile', '029 9999 9940', 'stamp', good), 'rb-net-r')->>'token';
  tk3 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Resent', 'email', 'rb-resent@example.com', 'mobile', '029 9999 9941', 'stamp', good), 'rb-net-r')->>'token';
  update public.report_signups set created_at = now() - interval '31 days' where email in ('rb-old@example.com', 'rb-resent@example.com', 'rb-one@example.com');
  update public.report_signups set last_sent_at = now() - interval '2 days' where email = 'rb-resent@example.com';
  perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'New', 'email', 'rb-new@example.com', 'mobile', '029 9999 9942', 'stamp', good), 'rb-net-s');
  out := out || 'the cleanup: unopened after 30 days gone, emailed lately or opened kept: ' || (not exists (select 1 from public.report_signups where email = 'rb-old@example.com')
    and exists (select 1 from public.report_signups where email = 'rb-resent@example.com') and exists (select 1 from public.report_signups where email = 'rb-one@example.com')
    and public.report_public_report(tk2, 'rb-net-r')->>'reason' = 'closed') || '; ';

  -- ── the site's cap: 100 sign-ups a day; the first refusal of the day hands the door Tim's email, the next ones don't ──
  insert into public.offer_hits (kind, net) select 'report_signup', 'rb-cap-' || g from generate_series(1, 100) g;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Cap', 'email', 'rb-cap@example.com', 'mobile', '029 9999 9943', 'stamp', good), 'rb-net-t');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Cap', 'email', 'rb-cap@example.com', 'mobile', '029 9999 9943', 'stamp', good), 'rb-net-u');
  out := out || 'the site''s cap of 100 a day: busy, Tim told once: ' || (j->>'ok' = 'false' and j->>'reason' = 'busy_site' and j->>'tell_tim' = 'true' and j->>'tim_email' is not null
    and j2->>'reason' = 'busy_site' and j2->>'tell_tim' is null and not exists (select 1 from public.report_signups where email = 'rb-cap@example.com')) || E';\n';
  delete from public.offer_hits where net like 'rb-cap-%' or kind = 'report_cap';

  -- ── the cache: an anonymous view reads the kept figures; a new sale shows within five minutes ──
  insert into public.market_sales (suburb, sold_on, price, address, property_type, bedrooms, source, source_ref) values ('Rbvale', td - 3, 610000, '11 Rbtest Street', 'House', 3, 'other', 'rb-sr-11');
  j := public.report_public_open('rb-net-v');
  out := out || 'the cache: a new sale not read again at once: ' || ((j->'suburbs'->>'Rbvale') = '1') || '; ';
  update public.report_cache set built_at = built_at - interval '6 minutes';
  j := public.report_public_open('rb-net-v'); j2 := public.report_public_report(tk1, 'rb-net-v');
  out := out || 'and read again after five minutes, in the teaser and the report: ' || ((j->'suburbs'->>'Rbvale') = '2'
    and exists (select 1 from jsonb_array_elements(j2->'rows') e where e->>1 = '11 Rbtest Street')) || '; ';
  update public.report_cache set to_on = to_on - 1;
  -- (fifth review) never a delete: live's market_sales_keep refuses one unless an agent is signed in. The sale is marked left out,
  -- as Tim's "leave out" does, so the next read leaves it out
  update public.market_sales set left_out = true, left_out_by = 'rb', left_out_at = now() where source_ref = 'rb-sr-11';
  insert into public.offer_hits (kind, net, at) values ('report_view', 'rb-old-mark', now() - interval '3 days');
  perform public.report_public_open('rb-net-v');
  out := out || 'an open prunes rate-limit marks over two days old: ' || (not exists (select 1 from public.offer_hits where net = 'rb-old-mark')) || '; ';
  out := out || 'a new day reads again: ' || ((public.report_public_open('rb-net-v')->'suburbs'->>'Rbvale') = '1') || '; ';
  out := out || 'nothing sent to LockedOn: ' || (not exists (select 1 from public.leads where created_by = 'sales report' and lockedon_added_at is not null)) || '; ';
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
