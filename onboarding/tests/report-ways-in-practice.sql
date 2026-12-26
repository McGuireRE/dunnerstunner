set local statement_timeout = '30s';
-- Rollback test for migration 110 (tests/report-ways-in-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong; the first line
-- counts them. Everything it adds is invented (people named Rwtest, emails at example.com, suburbs Rwvale and Rwhill, mobiles 029 9999 97xx).
-- Texting is on inside the block only; nothing is texted or emailed (the database only hands them to the door, which never sees these). On live:
-- at a quiet time, away from 10am and from each quarter hour, as 078's. It waits at most 3 seconds for any lock, then stops with nothing done.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; j3 jsonb; r record; s public.report_signups; s2 public.report_signups; s3 public.report_signups; l public.leads; l2 public.leads; c public.crm_contacts; pl public.person_links; q public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; stamp text; tk text; tk2 text; mt text; lt text; snap text; cid uuid; lid uuid; n int; code text;
  mine text[] := array['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown',
    'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_public_text_email', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
  helpers text[] := array['report_tag_reader', 'report_signup_known', 'report_phone_only', 'report_texts_side', 'report_more_mask', 'report_signup_own', 'report_known_note'];
  doors text[] := array['report_public_open_from', 'report_public_photos_from'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from (values ('agent_report_follow', '53270212f0d20be86177dc64bdec49a0'), ('agent_report_moves', 'a7bd9b1c437dfc14c46de8b12a736506'), ('agent_report_signups', '1c12b282e79d75c291d7af75b86c766e'), ('report_email_proven', '7876bfe8b631155cdacf67cd3011bb44'), ('report_public_more', 'e21c8040295904fbda3c163e7f5486f2'), ('report_public_report', '6c942ceee35aa315044f05f225266139'), ('report_public_report_kept', '3dd2a3a688c5258058a7227e89173182'), ('report_public_signup', 'e37e8a1afc42cd954378cd08d736b6d6'), ('report_public_text_email', 'cbaed427990681e8ae93d414bd76dd6f'), ('report_public_text_open', '684e3849ee6c5f5927c59226e41a75eb'), ('report_public_texts', '98c6940487eb4ab373d5dbaca444f1c2'), ('report_signup_guard', '2cadc4b871855c8183c365e078fd159f'), ('report_signup_join', '46bd224d2b3eab138d7c639dee84a84b'), ('report_signup_wall', '3265cca37614ddd31b3a19cdd49ef61c'), ('report_text_proven', 'bc1064a2e61be88356c8f2a4f82469b4'), ('report_texts_page', 'a5fe549c73bb5c8a5c1f7bfa939f1e61'), ('report_texts_shown', 'c406c2d80d5b5795dfb46b6edf5e4219')) x(n, m) where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 110 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers || doors)) then raise exception 'STOPPED: 110 is here already'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into rows_before from public.report_signups x;

  alter table public.report_signups add column if not exists instant_at timestamptz;
alter table public.report_signups add column if not exists repeat_of uuid references public.report_signups(id) on delete cascade;
alter table public.report_signups add column if not exists mail_gave text[] not null default '{}';
alter table public.report_signups add constraint report_signups_instant_check check ((instant_at is null or email_ask is not null) and (repeat_of is null or (instant_at is not null and email is null and lead_id is null and contact_id is null)));
alter table public.report_signups add constraint report_signups_mail_gave_check check (mail_gave <@ array['address', 'timing', 'call', 'own', 'away', 'mobile', 'same']);
comment on column public.report_signups.instant_at is 'When the report opened at once on an email typed (110). The email is not confirmed until email_proven_at.';
comment on column public.report_signups.repeat_of is 'The sign-up that already had the email typed (110): this row is one phone''s only, never a person or a lead.';
comment on column public.report_signups.mail_gave is 'What was given through the emailed link (110), kept from the phone that typed the email; same: that phone opened the link itself.';
create index if not exists report_signups_email_ask on public.report_signups (email_ask) where email_ask is not null;
create index if not exists report_signups_repeat_of on public.report_signups (repeat_of) where repeat_of is not null;
alter table public.report_signups drop constraint report_signups_reach_check;
alter table public.report_signups add constraint report_signups_reach_check check (email is not null or (way_in <> 'report' and mobile is not null and mobile_norm is not null) or (email_ask is not null and instant_at is not null));
drop index public.report_signups_mobile_no_email;
create unique index report_signups_mobile_no_email on public.report_signups (mobile_norm) where email is null and email_proven_at is null and instant_at is null;
alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind in ('info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change', 'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad',
  'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide', 'report_texts', 'report_text_open', 'report_text_cap', 'report_text_warn', 'report_text_refused', 'report_reader', 'report_reader_photos'));   -- 110: the last two

create or replace function public.report_tag_reader(t text) returns boolean language sql immutable set search_path to 'public' as $$
  select public.report_tag_clean(t) in ('email', 'newsletter', 'activepipe') or public.report_tag_clean(t) ~ '^(email|activepipe)-'
$$;
create or replace function public.report_signup_known(p_email text) returns public.report_signups language sql stable security definer set search_path to 'public' as $$
  select s.* from public.report_signups s where s.repeat_of is null
    and ((s.email = p_email and s.opened_at is not null) or (s.email_ask = p_email and (s.email_proven_at is not null or (s.instant_at is not null and s.lead_id is not null))))
   order by (s.email is not distinct from p_email) desc, (s.email_proven_at is not null) desc, s.created_at, s.id limit 1
$$;
create or replace function public.report_phone_only(p_token text, s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.instant_at is not null and s.token_hash = public.report_token_hash(p_token) and not 'same' = any (s.mail_gave)
$$;
create or replace function public.report_texts_side(p_token text, s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when 'mobile' = any (s.mail_gave) then case when public.report_phone_only(p_token, s) then 'none' else 'own' end
    when s.token_hash = public.report_token_hash(p_token) then 'own'
    when s.instant_at is not null and s.mobile is null and not exists (select 1 from public.report_texts x where x.signup_id = s.id) then 'own'   -- none given yet: either may
    else 'hidden' end
$$;
create or replace function public.report_more_mask(p_token text, s public.report_signups, j jsonb) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select case when not public.report_phone_only(p_token, s) then j
    else j || coalesce((select jsonb_object_agg(k, case when k in ('timing', 'own', 'away') then 'null'::jsonb else 'false'::jsonb end) from jsonb_object_keys(j) k where k in ('email', 'consent') or k = any (s.mail_gave)), '{}'::jsonb) end
$$;
create or replace function public.report_signup_own(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.crm_contacts x where x.id = p_contact and x.created_at >= s.created_at)
     and not exists (select 1 from public.crm_contacts d where d.custom->>'joined_to' = p_contact::text)
$$;
create or replace function public.report_known_note(s public.report_signups, p_words text) returns void language plpgsql security definer set search_path to 'public' as $$
declare lid uuid; nt text; line text; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ', not confirmed: ';
begin
  select x.lead_id into lid from public.report_signups x where x.id = s.repeat_of;
  if lid is null then return; end if;
  select coalesce(l.notes, '') into nt from public.leads l where l.id = lid for no key update nowait;
  if not found then return; end if;
  line := pre || 'another phone gave the email ' || s.email_ask || ' as ' || s.first_name || ' ' || s.last_name || '. It ' || left(p_words, 700);
  if length(nt) > 15000 or position(line in nt) > 0 or (length(nt) - length(replace(nt, pre, ''))) / length(pre) >= 10 then return; end if;
  update public.leads set notes = concat_ws(E'\n', nullif(nt, ''), line) where id = lid;
end $$;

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
  select x || case public.report_texts_side(p_token, s) when 'own' then '{}'::jsonb   -- 110: whose the number is
      when 'none' then jsonb_build_object('on', false, 'state', 'none', 'unchecked', false, 'suburb', null, 'suburbs', null, 'mobile', null, 'checked', false, 'texted', false, 'number_stopped', false, 'call_mobile', null, 'call_checked', false)   -- 110
      else jsonb_build_object('mobile', null, 'call_mobile', null, 'hidden', true) end from public.report_texts_state(s.id) x
$function$;

CREATE OR REPLACE FUNCTION public.report_texts_page(s report_signups)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('texts', public.report_texts_state(s.id), 'suburbs', coalesce((select c.teaser->'suburbs' from public.report_cache c where c.id = 1), '{}'::jsonb), 'groups', public.report_groups(),
    'look', jsonb_build_object('contact', public.report_look()->'contact'),
    'more', jsonb_build_object('call', public.report_call_open(s), 'off', s.lead_id is null and s.repeat_of is null, 'email', public.report_signup_email(s) is not null,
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
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  delete from public.report_signups where id = any (array(select x.id from public.report_signups x where x.repeat_of is not null and coalesce(x.last_opened_at, x.created_at) < now() - interval '30 days'
    and not exists (select 1 from public.report_texts t where t.signup_id = x.id and t.checked_at is not null) for update skip locked));
  update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null
   where id = any (array(select x.id from public.report_signups x where x.email_proven_at is null and x.instant_at is null and x.email_asked_at < now() - interval '30 days' for update skip locked));   -- (once, not for each row; 110: never one whose report opened at once, their email says the link is theirs to keep)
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
  s public.report_signups; k public.report_signups; nid uuid; mailn text; tk text; capped boolean;   -- 110
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  g := public.report_signup_guard(n, nw, p->>'stamp', p_spam);   -- 078: 068's guards, shared with the sale texts' sign-up
  if g is not null then return g; end if;   -- 078
  fn := public.report_name_clean(p->>'first_name'); ln := public.report_name_clean(p->>'last_name');   -- O’Neill typed on a phone is O'Neill
  em := lower(btrim(coalesce(p->>'email', ''))); mo := btrim(coalesce(p->>'mobile', ''));
  perform public.report_names_check(fn, ln);   -- 078: the same checks, shared
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;   -- 078: the same check, shared
  mn := case when mo = '' then null else public.crm_norm_value('mobile', mo) end;   -- 071: the form no longer asks for a mobile (an old page may still send one)
  if mo <> '' and (length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$') then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;   -- 071: only when one is sent
  mo := nullif(mo, '');   -- 071
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := public.report_tag_clean(p->>'tag');   -- 078: shared
  wants := coalesce(p->>'wants', '') = 'true';   -- the form's tick: wanted, never consent (that is given on the report)
  perform public.report_hit('report_signup', n);   -- 110: counted first, whatever comes of it
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  for i in 1 .. 8 loop
    begin
      perform pg_advisory_xact_lock(hashtext('report-signup:' || em));   -- one email at a time
      k := public.report_signup_known(em);
      if k.id is not null then
        perform 1 from public.report_signups x where x.id = k.id for key share nowait;
        if not found then raise exception using errcode = 'lock_not_available', message = 'The sign-up changed'; end if;
      end if;
      nid := gen_random_uuid(); tk := public.report_email_token(nid, em);
      insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, mainly, wants_update, via, tag, net_hash, email_ask, email_token_hash, email_asked_at, instant_at, opened_at, repeat_of)
      values (nid, public.report_token_hash(public.report_token(nid)), fn, ln, null, mo, mn, ml, wants, vi, tg, n, em, public.report_token_hash(tk), now(), now(), now(), k.id)
      returning * into s;
      if k.id is null then perform public.report_signup_join(nid); end if;   -- the lead, straight away
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;   -- nothing made: the page tries again
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  mailn := public.offer_net('mail:' || em);
  capped := public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3;
  if not capped then perform public.report_hit('report_send', mailn); end if;
  return jsonb_build_object('ok', true, 'send', not capped, 'id', nid, 'phone', public.report_token(nid),
    'token', case when k.id is null then tk when k.email_token_hash is null then public.report_token(k.id) else public.report_email_token(k.id, k.email_ask) end,
    'first_name', coalesce(k.first_name, s.first_name), 'email', em, 'contact', public.report_look()->'contact') || case when capped then jsonb_build_object('reason', 'already_sent') else '{}'::jsonb end;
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
  select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
  if cid is null then raise exception 'No person'; end if;
  else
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
  if s.email is not null then perform public.lead_method(cid, 'email', s.email, null, 'given', null, null); end if;   -- 078: only when there is one
  if mb = 'new' then
    perform public.lead_method(cid, 'phone', s.mobile, null, 'given', null, null);   -- a NZ mobile is kept as a mobile (lead_method)
  elsif not exists (select 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm) then
    ml := 'Gave the mobile ' || s.mobile || ' on the form.';
  end if;
  if mb = 'new' and dbt is null then
    select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
  end if;
  if dc is not null then perform 1 from public.crm_contacts where id = dc for key share nowait; end if;
  if lid is null then
    cf := 'Dunedin sales report, ' || case s.way_in when 'texts_page' then 'sale texts page' || case when s.via = 'print' then ', printed QR code' else '' end
        when 'texts_panel' then 'sale texts panel' else case when s.via = 'print' then 'printed QR code' else 'online' end end || case when s.tag <> '' then ' (' || s.tag || ')' else '' end;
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
      select * into s from public.report_signups where id = p_id for update nowait;
      if s.id is null or s.email_token_hash is distinct from p_hash then return 'closed'; end if;
      if s.email_proven_at is not null then return 'done'; end if;
      if s.instant_at is null and s.email_asked_at < now() - interval '30 days' then return 'closed'; end if;   -- 110: a report that opened at once: their link is theirs to keep
      em := s.email_ask;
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
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
        if k.id is not null and k.archived_at is null and (public.report_signup_reach(s, k.id) or (s.instant_at is not null and s.way_in = 'report')) then c := k; end if;   -- 110: the form's own person had no email to know them by; Tim's "Same person" is what says who they are (still only while on the lead, below)
      end if;
      onlead := c.id is not null and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = c.id);
      if onlead then
        perform 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = em for update nowait;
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
  update public.report_signups set email = case when exists (select 1 from public.report_signups o where o.email = em and o.id <> s.id) then null else em end, email_proven_at = now(),
    contact_id = case when onlead then c.id else contact_id end where id = s.id;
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
declare n text := public.offer_net(p_net); s public.report_signups; w record; r jsonb; eid uuid; was text;   -- 078
begin
  if public.offer_hit_count('report_view', n, null, interval '1 hour') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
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
  select * into w from public.report_window();
  perform public.report_cache_fresh();
  if public.report_signup_wall(s) then
    return jsonb_build_object('ok', true, 'limited', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on) || public.report_texts_page(s);
  end if;
  select c.rows into r from public.report_cache c where c.id = 1;
  return jsonb_build_object('ok', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on, 'rows', coalesce(r, '[]'::jsonb), 'groups', public.report_groups(),
    'look', public.report_look(), 'consent_ask', public.report_consent_ask(),
    'more', public.report_more_mask(p_token, s, jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s), 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null and s.repeat_of is null, 'email', public.report_signup_email(s) is not null)),   -- 071: a comma, not the end. 110: the phone hears only its own
    'texts', public.report_texts_shown(p_token, s))
    || case when public.report_phone_only(p_token, s) and s.email_proven_at is null then jsonb_build_object('mail', jsonb_build_object('to', s.email_ask, 'failed', s.send_error is not null)) else '{}'::jsonb end;   -- 071: the card "Know the moment a home sells near you"
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_report_kept(p_token text, p_net text, p_kept text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare j jsonb := public.report_public_report(p_token, p_net); s public.report_signups := public.report_by_token(p_token);
begin
  if j->>'ok' = 'true' and s.instant_at is not null and s.token_hash = public.report_token_hash(p_kept) and s.email_token_hash = public.report_token_hash(p_token) and not 'same' = any (s.mail_gave) then
    update public.report_signups set mail_gave = mail_gave || 'same'::text where id = s.id returning * into s;
  end if;
  if j->>'ok' = 'true' and s.token_hash = public.report_token_hash(p_kept) then j := j || jsonb_build_object('mine', true, 'texts', public.report_texts_shown(p_kept, s)); end if;
  return j;
end $function$;

CREATE OR REPLACE FUNCTION public.report_public_text_open(p_code text, p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); g public.text_log; r public.report_texts; s public.report_signups; rows_ jsonb; home jsonb; others jsonb := '[]'::jsonb; vw text := 'on'; wall boolean; tk text; w jsonb;   -- 110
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
  for i in 1 .. 8 loop
    begin
      if not public.report_text_checked(g.id, r.id) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
      select * into r from public.report_texts where id = r.id; select * into s from public.report_signups where id = s.id;
      if r.proven_at is null then perform public.report_text_proven(r.id); end if;
      if s.opened_at is null then perform public.report_signup_join(s.id); end if;
      exit;
    exception when lock_not_available then
      if i = 8 then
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
    update public.report_signups set dismissed_at = case when opened_at is not null and lead_id is null and repeat_of is null then coalesce(dismissed_at, now()) else dismissed_at end,
      opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  end if;
  tk := case when 'mobile' = any (s.mail_gave) and s.email_proven_at is not null then public.report_email_token(s.id, s.email_ask) else public.report_token(s.id) end;
  w := public.report_texts_page(s);
  return jsonb_build_object('ok', true, 'token', tk, 'suburb', g.lands,   -- 077: the suburb the text was about, for the page to open on
    'view', vw, 'open', not wall, 'first_name', s.first_name, 'home', home, 'others', others, 'gone', g.purpose = 'report_sold' and home is null) || w
    || case when s.instant_at is null then '{}'::jsonb else jsonb_build_object('texts', public.report_texts_shown(tk, s), 'more', public.report_more_mask(tk, s, w->'more')) end;   -- 110: only that code's own answers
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
  select * into s from public.report_signups where id = r.signup_id for update nowait;
  select * into r from public.report_texts where id = p_req for update nowait;
  if r.checked_at is null or r.proven_at is not null or r.status = 'stopped' then return false; end if;
  mn := public.crm_norm_value('mobile', r.mobile);
  keep_old := s.mobile is not null and s.mobile_norm is distinct from mn
    and not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false);
  if s.lead_id is not null and s.contact_id is not null then
    select * into l from public.leads where id = s.lead_id for no key update nowait;
    select * into c from public.crm_contacts where id = s.contact_id for no key update nowait;
    perform 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id for no key update nowait;
    isnew := c.id is not null and c.archived_at is null and c.created_at >= s.created_at
      and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.contact_id = c.id and x.matched_by = 'new');
    if isnew and s.instant_at is not null and s.way_in = 'report' and not s.mail_gave && array['mobile', 'same'] and not public.report_signup_own(s, c.id) then isnew := false; end if;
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
    if l.id is not null and keep_old then   -- 071 (third review): proven by any of their text links, kept for good (report_text_proven_by)
      if position(s.mobile in coalesce(l.said, '')) = 0 then
        ml := 'Earlier mobile on the form: ' || s.mobile || '.';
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
  if not keep_old then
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
declare s public.report_signups; em text := lower(btrim(coalesce(p_email, ''))); mailn text; tk text; k public.report_signups; capped boolean;   -- 110: k, capped
begin
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if not public.report_signup_wall(s) and (s.instant_at is null or s.email_proven_at is not null) then return jsonb_build_object('ok', true, 'open', true, 'send', false); end if;
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;
  select * into s from public.report_signups where id = s.id for update;
  if s.id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if not public.report_signup_wall(s) and (s.instant_at is null or s.email_proven_at is not null) then return jsonb_build_object('ok', true, 'open', true, 'send', false); end if;   -- opened meanwhile
  if public.offer_hit_count('report_send', 'sig:' || s.id::text, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_emails'); end if;
  perform public.report_hit('report_send', 'sig:' || s.id::text);
  perform pg_advisory_xact_lock(hashtext('report-signup:' || em));
  mailn := public.offer_net('mail:' || em);
  capped := public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3;
  if not capped then perform public.report_hit('report_send', mailn); end if;
  tk := public.report_email_token(s.id, em);
  for i in 1 .. 8 loop
    begin
      if s.repeat_of is not null then
        k := public.report_signup_known(em);
        if k.id is not null then
          perform 1 from public.report_signups x where x.id = k.id for key share nowait;
          if not found then raise exception using errcode = 'lock_not_available', message = 'The sign-up changed'; end if;
        end if;
      end if;
      update public.report_signups set email_ask = em, email_token_hash = public.report_token_hash(tk), email_asked_at = now(), instant_at = coalesce(instant_at, now()), repeat_of = k.id, send_error = null where id = s.id;
      if s.repeat_of is not null and k.id is null then
        perform public.report_signup_join(s.id);
        update public.report_texts set proven_at = null where signup_id = s.id and checked_at is not null and status <> 'stopped';   -- their checked number goes on the new person with the next run
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  return jsonb_build_object('ok', true, 'now', true, 'send', not capped, 'id', s.id,   -- 110: now: the report is open to this phone. (The email carries the known sign-up's own link, as report_public_signup)
    'token', case when k.id is null then tk when k.email_token_hash is null then public.report_token(k.id) else public.report_email_token(k.id, k.email_ask) end,
    'first_name', coalesce(k.first_name, s.first_name), 'email', em, 'contact', public.report_look()->'contact');
end $function$;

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
      'own_home', s.own_home, 'own_away', s.own_away,   -- 079
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at,
      'email_asked_at', case when s.email_proven_at is null then s.email_asked_at end)   -- 078: asked for the full report by email, not opened yet (the email itself is not shown until it is)
      || jsonb_build_object('email_typed', case when s.email is null and s.email_proven_at is null and s.instant_at is not null then s.email_ask end)   -- 110: typed, not confirmed: to read, never to send to
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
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
      'email_typed', case when s.email is null and s.email_proven_at is null and s.instant_at is not null then s.email_ask end)   -- 110: typed, not confirmed yet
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
  sd text; byphone boolean;   -- 110: whose the number is (report_texts_side)
  hid jsonb := '{}';   -- 078: hidden, when the page must not be told this number (it is for Tim's email only)
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  select * into s from public.report_signups where id = s.id for update;   -- 110: read again, now it is held
  if s.id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  sd := public.report_texts_side(p_token, s); byphone := s.token_hash = public.report_token_hash(p_token);   -- 110
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  if sd = 'hidden' then hid := jsonb_build_object('hidden', true); end if;   -- 078. 110: by whose number it is
  if sd = 'none' then
    if coalesce(p->>'stop', '') = 'true' then return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', null); end if;
    if coalesce(p->>'call', '') <> 'true' then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
    mo := btrim(coalesce(p->>'mobile', ''));
    if mo <> '' and (public.report_text_e164(mo) is null or length(mo) > 20) then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
    return jsonb_build_object('ok', true, 'mobile', nullif(mo, ''), 'checked', case when mo <> '' then false end, 'send', null);
  end if;
  if coalesce(p->>'stop', '') = 'true' then
    if r.id is not null then
      update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where id = r.id;
    end if;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', null);   -- 078
  end if;
  mo := case when public.report_signup_wall(s) or hid ? 'hidden' then '' else btrim(coalesce(p->>'mobile', '')) end;
  if coalesce(p->>'call', '') = 'true' then
    if mo = '' then
      select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1;
      if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null) || hid; end if;
      return jsonb_build_object('ok', true, 'mobile', coalesce(c.mobile, r.mobile, s.mobile), 'checked', case when c.id is not null or r.id is not null then false end, 'send', null) || hid;
    end if;
    e164 := public.report_text_e164(mo);
    if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
    select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.mobile_e164 = e164 and x.checked_at is not null order by x.checked_at desc limit 1;
    if pv is null and public.report_text_proven_by(s.id, e164) then pv := mo; end if;   -- (third review) proven by an earlier link of theirs
    if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;   -- already proven: nothing sent
    if s.instant_at is not null and not byphone and not 'mobile' = any (s.mail_gave) then update public.report_signups set mail_gave = mail_gave || 'mobile'::text where id = s.id returning * into s; end if;   -- 110: given through the emailed link
    if s.repeat_of is not null then   -- 110: for Tim, in the known lead's notes; when that lead is held just now, his email about the call says it
      begin perform public.report_known_note(s, 'gave the mobile ' || mo || ' for a call, not checked.'); exception when lock_not_available then null; end;
    end if;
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
    if on_ and coalesce(p->>'ready', '') <> 'false' and c.status in ('waiting', 'unchecked') and nhits < 3 and not public.text_stopped(e164)   -- 071 (third review): ready
       and not exists (select 1 from public.text_log x join public.report_texts o on o.id = x.ref_id where x.ref_kind = 'report_texts' and o.signup_id = s.id and x.to_norm = e164
                         and x.purpose in ('report_first', 'report_call') and x.status <> 'failed')
       and not exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and x.created_at > now() - interval '1 day') then
      cap := public.report_text_cap();
      if cap is null then
        code := public.report_text_code();
        fname := public.report_text_gsm(s.first_name);
        fname := case when fname = '' or fname ~ '\.[A-Za-z]' or length(fname) > 20 then '' else ' ' || fname end;
        snd := public.report_text_queue(c.id, e164, 'Thanks' || fname || '. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: ' || public.report_text_link(code) || ' Reply STOP to end.',
          'report_call', code, null);
        update public.report_texts set call_words = w->>'call_words', call_words_at = now() where id = c.id returning * into c;
      end if;
    end if;
    return jsonb_build_object('ok', true, 'mobile', c.mobile, 'checked', false, 'send', snd) || coalesce(cap, '{}'::jsonb);
  end if;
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
  proven := (not newnum and r.checked_at is not null) or public.report_text_proven_by(s.id, e164);
  recent := r.id is not null and exists (select 1 from public.text_log x where x.ref_kind = 'report_texts' and x.ref_id = r.id and x.to_norm = e164
    and x.purpose = 'report_first' and x.status <> 'failed' and x.created_at > now() - interval '30 days');
  owed := newnum or r.status in ('stopped', 'unchecked') or (r.status = 'waiting' and not recent);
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
  if s.instant_at is not null and not byphone and not 'mobile' = any (s.mail_gave) and not hid ? 'hidden' then update public.report_signups set mail_gave = mail_gave || 'mobile'::text where id = s.id returning * into s; end if;   -- 110: given through the emailed link
  if s.repeat_of is not null and newnum then   -- 110: for Tim; said again, checked, when their text's link is opened (report_text_proven)
    begin perform public.report_known_note(s, 'gave the mobile ' || mo || ' for sale texts, not checked yet.'); exception when lock_not_available then null; end;
  end if;
  if r.id is null then
    insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to)
    values (s.id, 'sold', ent, ents, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now()) returning * into r;   -- (third review) proven
  elsif newnum then
    update public.report_texts set suburb = ent, suburbs = ents, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
      checked_at = case when proven then now() end, proven_at = null,   -- (third review) proven
      stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(), seen_to = now(), pending_to = null where id = r.id returning * into r;
  elsif owed then
    update public.report_texts set suburb = ent, suburbs = ents, status = case when proven then 'checked' else 'waiting' end,   -- (third review) proven
      checked_at = case when proven then coalesce(checked_at, now()) end, proven_at = case when proven then proven_at end,   -- (third review)
      asked_at = case when proven then asked_at else now() end, stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(),
      seen_to = now(), pending_to = null where id = r.id returning * into r;
  else
    update public.report_texts set suburb = ent, suburbs = ents, consent_words = case when ents <@ suburbs then consent_words else w->>'words' end,
      consent_at = case when ents <@ suburbs then consent_at else now() end where id = r.id returning * into r;
  end if;
  if first_ then
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_confirm(ents, public.report_text_link(code)), 'report_first', code, null);
    update public.text_log set lands = ent where id = (snd->>'log_id')::uuid;
  end if;
  return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', snd, 'already_texted', again and r.status = 'waiting');   -- 078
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
  po boolean; mg text[];   -- 110: po, asked by the phone that typed an email and has not opened its link; mg, what came through that link
  pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null or (s.lead_id is null and s.repeat_of is null) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if public.offer_hit_count('report_more', 'sig:' || s.id::text, null, interval '1 hour') >= 20 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_more', 'sig:' || s.id::text);
  select * into s from public.report_signups where id = s.id for update;
  po := public.report_phone_only(p_token, s); mg := s.mail_gave;   -- 110
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  ow := nullif(coalesce(p->>'own', ''), ''); aw := nullif(coalesce(p->>'away', ''), '');
  if ow not in ('here', 'elsewhere', 'no') or aw not in ('yes', 'no') then raise exception 'Please choose one'; end if;
  if ow = 'here' then
    ow := 'in ' || coalesce((select e from unnest(public.report_text_entries((select x.rows from public.report_cache x where x.id = 1))
        || coalesce((select x.suburbs from public.report_texts x where x.signup_id = s.id and x.kind = 'sold'), '{}')) e where e = p->>'own_in' limit 1), 'Dunedin');
  end if;
  if s.repeat_of is not null then
    if a <> '' and lower(a) <> lower(s.address) then lines := lines || ', gave the address ' || a; end if;
    if tm is not null and tm is distinct from s.timing then lines := lines || ', is thinking of moving ' || case tm when 'soon' then 'in the next 6 months' when 'year' then 'in 6 to 12 months' else '(just keeping an eye on things)' end; end if;
    if ow is not null and ow is distinct from s.own_home then lines := lines || case ow when 'elsewhere' then ', owns a home elsewhere in Dunedin' when 'no' then ', doesn''t own a home in Dunedin' else ', owns a home ' || ow end; end if;
    if aw is not null and aw is distinct from s.own_away then lines := lines || case aw when 'yes' then ', owns a home outside Dunedin' else ', doesn''t own a home outside Dunedin' end; end if;
    if coalesce(p->>'call', '') = 'true' and not public.report_call_open(s) then callnew := true; lines := lines || ', asked Tim to call them'; end if;
    if lines <> '' then
      for i in 1 .. 8 loop
        begin
          perform public.report_known_note(s, substr(lines, 3) || '.');
          exit;
        exception when lock_not_available then
          if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
        end;
        perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
      end loop;
    end if;
    update public.report_signups set address = case when address = '' then a else address end, timing = coalesce(tm, timing), own_home = coalesce(ow, own_home), own_away = coalesce(aw, own_away),
      call_asked_at = case when callnew then now() else call_asked_at end, call_mailed_at = case when callnew then null else call_mailed_at end, call_mail_error = case when callnew then null else call_mail_error end,
      more_at = now() where id = s.id returning * into s;
    return jsonb_build_object('ok', true, 'more', public.report_more_mask(p_token, s, jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s), 'consent', s.consent, 'wants', s.wants_update,
        'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away)))
      || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', (select x.lead_id from public.report_signups x where x.id = s.repeat_of),
           'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
           'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', null, 'email_typed', s.email_ask, 'repeat', true, 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
             'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update, 'step', false, 'connected', false)) else '{}'::jsonb end;
  end if;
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
     and public.report_signup_reach(s, k.id) then   -- 078: the proven email, or the proven mobile when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id returning * into s;
  end if;
  if po and s.way_in = 'report' and c.id is not null and not public.report_signup_own(s, c.id) then c := null; end if;   -- 110: once Tim has joined anyone else's record with theirs, what the phone types changes no person
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null and not po then   -- 078: the update is an email, so never without one. 110: nor from a phone that never opened its link
    update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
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
  if ow is distinct from s.own_home and ow is not null then
    update public.report_signups set own_home = ow where id = s.id returning * into s;
    if s.instant_at is not null and not po then mg := mg || 'own'::text; end if;   -- 110: through the emailed link
    lines := lines || case ow when 'elsewhere' then ' Owns a home elsewhere in Dunedin.' when 'no' then ' Doesn''t own a home in Dunedin.' else ' Owns a home ' || ow || '.' end;
  end if;
  if aw is distinct from s.own_away and aw is not null then
    update public.report_signups set own_away = aw where id = s.id returning * into s;
    if s.instant_at is not null and not po then mg := mg || 'away'::text; end if;   -- 110
    lines := lines || case aw when 'yes' then ' Owns a home outside Dunedin.' else ' Doesn''t own a home outside Dunedin.' end;
  end if;
  if a <> '' and s.address = '' then
    update public.report_signups set address = a where id = s.id;
    if s.instant_at is not null and not po then mg := mg || 'address'::text; end if;   -- 110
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
    if s.instant_at is not null and not po then mg := mg || 'timing'::text; end if;   -- 110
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
    if not public.report_call_open(s) then   -- 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
      callnew := true;
      if s.instant_at is not null and not po then mg := mg || 'call'::text; end if;   -- 110
      update public.report_signups set call_asked_at = now(), call_mailed_at = null, call_mail_error = null where id = s.id;   -- 078: the email about this ask, not the last one's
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
  if po then
    if a <> '' then mg := array_remove(mg, 'address'); end if;
    if tm is not null then mg := array_remove(mg, 'timing'); end if;
    if ow is not null then mg := array_remove(mg, 'own'); end if;
    if aw is not null then mg := array_remove(mg, 'away'); end if;
    if coalesce(p->>'call', '') = 'true' then mg := array_remove(mg, 'call'); end if;
  end if;
  update public.report_signups set more_at = now(), mail_gave = array(select distinct e from unnest(mg) e order by e) where id = s.id returning * into s;   -- 110: mail_gave
  return jsonb_build_object('ok', true, 'more', public.report_more_mask(p_token, s, jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s),   -- 078. 110: the phone hears only its own
      'consent', s.consent, 'wants', s.wants_update,
      'own', case when s.own_home like 'in %' then 'here' else s.own_home end, 'away', s.own_away)))   -- 079: which are answered, never the suburb
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', public.report_signup_email(s), 'email_typed', case when s.instant_at is not null and s.email_proven_at is null then s.email_ask end, 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update,
           'step', stepok, 'connected', l.connected_at is not null)) else '{}'::jsonb end;   -- (fourth review) so Tim's email says what happened
end $function$;

create or replace function public.report_public_open_from(p_net text, p_tag text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare n text := public.offer_net(p_net); j jsonb := public.report_public_open(p_net); r jsonb;
begin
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
  select * into w from public.report_window();
  select coalesce(jsonb_object_agg(x.id, (select coalesce(jsonb_agg(e->>'path' order by (e->>'position')::int nulls last, o), '[]'::jsonb)
           from jsonb_array_elements(x.photos) with ordinality as q(e, o) where coalesce(e->>'path', '') ~ '^sales/[A-Za-z0-9/._-]{1,250}$' and e->>'path' !~ '\.\.')), '{}'::jsonb)
    into r from public.sales_library_read('prospects', coalesce(p_ids, '{}')) x
   where x.sold_on >= w.from_on and x.sold_on <= w.to_on and x.home and x.counts and not x.left_out and x.price > 0;
  return jsonb_build_object('ok', true, 'photos', r);
end $$;

revoke all on function public.report_tag_reader(text), public.report_signup_known(text), public.report_phone_only(text, public.report_signups), public.report_texts_side(text, public.report_signups),
  public.report_more_mask(text, public.report_signups, jsonb), public.report_signup_own(public.report_signups, uuid), public.report_known_note(public.report_signups, text) from public, anon, authenticated, service_role;
revoke all on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]) from public, anon, authenticated;
grant execute on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]) to service_role;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine || helpers || doors);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_after from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg((to_jsonb(x) - array['instant_at', 'repeat_of', 'mail_gave'])::text, '|' order by x.id), '')) into rows_after from public.report_signups x;
  if coalesce((others_before = others_after), false) then out := out || 'no other function changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO OTHER FUNCTION CHANGED IS WRONG; '; end if;
  if coalesce((meta_before = meta_after), false) then out := out || 'the changed ones keep their owner, grants and security; '; good := good + 1; else bad := bad + 1; out := out || 'THE CHANGED ONES KEEP THEIR OWNER, GRANTS AND SECURITY IS WRONG; '; end if;
  if coalesce((trg_before = trg_after), false) then out := out || 'no trigger or policy changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TRIGGER OR POLICY CHANGED IS WRONG; '; end if;
  if coalesce((rows_before = rows_after and not exists (select 1 from public.report_signups where instant_at is not null or repeat_of is not null or mail_gave <> '{}')), false) then out := out || 'every sign-up from before is as it was; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY SIGN-UP FROM BEFORE IS AS IT WAS IS WRONG; '; end if;
  if coalesce(((select count(*) = 2 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (doors))), false) then out := out || 'the two for the door are the service role''s only; '; good := good + 1; else bad := bad + 1; out := out || 'THE TWO FOR THE DOOR ARE THE SERVICE ROLE''S ONLY IS WRONG; '; end if;
  if coalesce(((select count(*) = 7 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers))), false) then out := out || 'nobody can call the small ones; '; good := good + 1; else bad := bad + 1; out := out || 'NOBODY CAN CALL THE SMALL ONES IS WRONG; '; end if;

  -- ── room to work in ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rwvale', today - 3, 612000, 'other', '21 Rwexample Street', 24, now() - interval '3 hours'), ('Rwhill', today - 5, 700000, 'other', '1 Rwhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  stamp := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);

  -- ── the readers of Tim's emails: one list ──
  if coalesce(((select bool_and(public.report_tag_reader(t)) from unnest(array['email', 'newsletter', 'activepipe', 'email-2026', 'activepipe-spring', 'EMAIL']) t)), false) then out := out || 'his emails'' tags go straight in; '; good := good + 1; else bad := bad + 1; out := out || 'HIS EMAILS'' TAGS GO STRAIGHT IN IS WRONG; '; end if;
  if coalesce(((select not bool_or(public.report_tag_reader(t)) from unnest(array['', null, 'print', 'print-letters', 'text', 'front', 'website', 'facebook', 'emails', 'email_', 'newsletter-2', 'my-email', 'activepipes', 'email 1']) t)), false) then out := out || 'every other tag, and none, gets the form; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY OTHER TAG, AND NONE, GETS THE FORM IS WRONG; '; end if;
  j := public.report_public_open_from('rw-net-0', 'email-december'); j2 := public.report_public_open('rw-net-0'); j3 := public.report_public_open_from('rw-net-0', 'print');
  if coalesce((j->>'reader' = 'true' and exists (select 1 from jsonb_array_elements(j->'rows') e where e->>1 = '21 Rwexample Street') and j ? 'stamp' and j ? 'look'), false) then out := out || 'a reader gets the rows at once; '; good := good + 1; else bad := bad + 1; out := out || 'A READER GETS THE ROWS AT ONCE IS WRONG; '; end if;
  if coalesce((not (j ? 'more') and not (j ? 'first_name') and not (j ? 'consent_ask') and not (j->'texts' ? 'state')), false) then out := out || 'and no answers, name or texts of anyone''s; '; good := good + 1; else bad := bad + 1; out := out || 'AND NO ANSWERS, NAME OR TEXTS OF ANYONE''S IS WRONG; '; end if;
  if coalesce(((j3 - 'stamp') = (j2 - 'stamp') and not (j3 ? 'rows')), false) then out := out || 'anyone else gets the public page as before; '; good := good + 1; else bad := bad + 1; out := out || 'ANYONE ELSE GETS THE PUBLIC PAGE AS BEFORE IS WRONG; '; end if;
  insert into public.offer_hits (kind, net) select 'report_reader', public.offer_net('rw-net-0b') from generate_series(1, 240);
  j := public.report_public_open_from('rw-net-0b', 'email'); if coalesce((j->>'ok' = 'true' and not (j ? 'rows') and not (j ? 'reader')), false) then out := out || 'past its own limit a reader gets the form, never an error; '; good := good + 1; else bad := bad + 1; out := out || 'PAST ITS OWN LIMIT A READER GETS THE FORM, NEVER AN ERROR IS WRONG; '; end if;
  j := public.report_public_photos_from('rw-net-0', 'email', '{}'); if coalesce((j->>'ok' = 'true' and j->'photos' = '{}'::jsonb), false) then out := out || 'their photos open; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR PHOTOS OPEN IS WRONG; '; end if;
  if coalesce((public.report_public_photos_from('rw-net-0', 'print', '{}')->>'reason' = 'closed'), false) then out := out || 'and only theirs; '; good := good + 1; else bad := bad + 1; out := out || 'AND ONLY THEIRS IS WRONG; '; end if;
  if coalesce((public.report_public_photos_from('rw-net-0', 'email', array(select gen_random_uuid() from generate_series(1, 25)))->>'reason' = 'too_many'), false) then out := out || 'at most 24 homes at a time; '; good := good + 1; else bad := bad + 1; out := out || 'AT MOST 24 HOMES AT A TIME IS WRONG; '; end if;
  insert into public.offer_hits (kind, net) select 'report_reader_photos', public.offer_net('rw-net-0c') from generate_series(1, 600);
  if coalesce((public.report_public_photos_from('rw-net-0c', 'email', '{}')->>'reason' = 'busy_network'), false) then out := out || 'with a limit of their own; '; good := good + 1; else bad := bad + 1; out := out || 'WITH A LIMIT OF THEIR OWN IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.report_signups where net_hash = public.offer_net('rw-net-0'))), false) then out := out || 'nothing is kept about a reader; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING IS KEPT ABOUT A READER IS WRONG; '; end if;

  -- ── a new email: in at once ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnew', 'email', 'RW-new@example.com', 'stamp', stamp, 'tag', 'print-letters', 'via', 'print'), 'rw-net-1');
  select * into s from public.report_signups where email_ask = 'rw-new@example.com'; select * into l from public.leads where id = s.lead_id; select * into c from public.crm_contacts where id = s.contact_id;
  tk := j->>'phone'; mt := j->>'token';
  if coalesce((j->>'ok' = 'true' and j->>'send' = 'true' and j->>'id' = s.id::text and j->>'email' = 'rw-new@example.com'), false) then out := out || 'a new email: kept, and its link to send; '; good := good + 1; else bad := bad + 1; out := out || 'A NEW EMAIL: KEPT, AND ITS LINK TO SEND IS WRONG; '; end if;
  if coalesce((length(tk) = 43 and length(mt) = 43 and tk <> mt and s.token_hash = public.report_token_hash(tk) and s.email_token_hash = public.report_token_hash(mt)), false) then out := out || 'the phone''s code is not the email''s; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE''S CODE IS NOT THE EMAIL''S IS WRONG; '; end if;
  if coalesce((s.email is null and s.email_proven_at is null and s.instant_at is not null and s.repeat_of is null and s.opened_at is not null), false) then out := out || 'the email is only typed; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAIL IS ONLY TYPED IS WRONG; '; end if;
  if coalesce((l.status = 'open' and l.came_from = 'Dunedin sales report, printed QR code (print-letters)' and l.contact_id = c.id and c.relationship = 'lead' and c.created_at = now()), false) then out := out || 'the person and the lead are made straight away, with where they came from; '; good := good + 1; else bad := bad + 1; out := out || 'THE PERSON AND THE LEAD ARE MADE STRAIGHT AWAY, WITH WHERE THEY CAME FROM IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.crm_contact_methods where contact_id = c.id)), false) then out := out || 'the email is not on their record; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAIL IS NOT ON THEIR RECORD IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-1');
  if coalesce((j->>'ok' = 'true' and not (j ? 'limited') and jsonb_array_length(j->'rows') > 0 and j->>'first_name' = 'Rwtest'), false) then out := out || 'the whole report opens on the phone''s code; '; good := good + 1; else bad := bad + 1; out := out || 'THE WHOLE REPORT OPENS ON THE PHONE''S CODE IS WRONG; '; end if;
  if coalesce((j->'mail' = '{"to": "rw-new@example.com", "failed": false}'::jsonb and j->'more'->>'email' = 'false' and j->'more'->>'off' = 'false'), false) then out := out || 'it is told where the link went, and that the email is not confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'IT IS TOLD WHERE THE LINK WENT, AND THAT THE EMAIL IS NOT CONFIRMED IS WRONG; '; end if;
  perform public.report_public_mailed(s.id, 'link', 'no'); if coalesce((public.report_public_report(tk, 'rw-net-1')->'mail'->>'failed' = 'true'), false) then out := out || 'and when it did not go; '; good := good + 1; else bad := bad + 1; out := out || 'AND WHEN IT DID NOT GO IS WRONG; '; end if;
  perform public.report_public_mailed(s.id, 'link', null);
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id)->0; if coalesce((j->'email' = 'null'::jsonb and j->>'email_typed' = 'rw-new@example.com'), false) then out := out || 'tim sees the email as typed, never as theirs; '; good := good + 1; else bad := bad + 1; out := out || 'TIM SEES THE EMAIL AS TYPED, NEVER AS THEIRS IS WRONG; '; end if;
  if coalesce(((select e->>'email_typed' from jsonb_array_elements(public.agent_report_follow()) e where e->>'id' = s.id::text) = 'rw-new@example.com'), false) then out := out || 'on his list too; '; good := good + 1; else bad := bad + 1; out := out || 'ON HIS LIST TOO IS WRONG; '; end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text)), false) then out := out || 'they are not in waiting to open; '; good := good + 1; else bad := bad + 1; out := out || 'THEY ARE NOT IN WAITING TO OPEN IS WRONG; '; end if;
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk, 'rw-net-1', '{"consent": true, "timing": "soon"}'); select * into s from public.report_signups where id = s.id;
  if coalesce((not s.consent and j->'more'->>'consent' = 'false' and s.timing = 'soon'), false) then out := out || 'the market update waits for a confirmed email; their timing is kept; '; good := good + 1; else bad := bad + 1; out := out || 'THE MARKET UPDATE WAITS FOR A CONFIRMED EMAIL; THEIR TIMING IS KEPT IS WRONG; '; end if;

  -- ── the same email again: the same answer, and nothing of the first one's ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwother', 'last_name', 'Rwname', 'email', 'rw-new@example.com', 'stamp', stamp), 'rw-net-2');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwother', 'last_name', 'Rwname', 'email', 'rw-fresh@example.com', 'stamp', stamp), 'rw-net-3');
  if coalesce(((select string_agg(k, ',' order by k) from jsonb_object_keys(j) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j2) k) and j->>'send' = j2->>'send' and length(j->>'phone') = length(j2->>'phone') and j->'contact' = j2->'contact'), false) then out := out || 'a known email and a new one: the same answer in every part; '; good := good + 1; else bad := bad + 1; out := out || 'A KNOWN EMAIL AND A NEW ONE: THE SAME ANSWER IN EVERY PART IS WRONG; '; end if;
  select * into s2 from public.report_signups where id = (j->>'id')::uuid; tk2 := j->>'phone';
  if coalesce((s2.repeat_of = s.id and s2.contact_id is null and s2.lead_id is null and tk2 not in (tk, mt)), false) then out := out || 'a repeat: this phone''s own row and code, no person and no lead; '; good := good + 1; else bad := bad + 1; out := out || 'A REPEAT: THIS PHONE''S OWN ROW AND CODE, NO PERSON AND NO LEAD IS WRONG; '; end if;
  if coalesce((j->>'token' = mt), false) then out := out || 'the email carries the first sign-up''s own link; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAIL CARRIES THE FIRST SIGN-UP''S OWN LINK IS WRONG; '; end if;
  if coalesce(((select count(*) from public.leads where came_from like 'Dunedin sales report%' and created_at = now()) = 2), false) then out := out || 'one lead for each email; '; good := good + 1; else bad := bad + 1; out := out || 'ONE LEAD FOR EACH EMAIL IS WRONG; '; end if;
  j := public.report_public_report(tk2, 'rw-net-2'); j3 := public.report_public_report(j2->>'phone', 'rw-net-3');
  if coalesce(((j - array['mail', 'rows', 'look']) = (j3 - array['mail', 'rows', 'look']) and j->'mail'->>'to' = 'rw-new@example.com' and j3->'mail'->>'to' = 'rw-fresh@example.com'), false) then out := out || 'and their two reports read the same; '; good := good + 1; else bad := bad + 1; out := out || 'AND THEIR TWO REPORTS READ THE SAME IS WRONG; '; end if;
  if coalesce((j->>'first_name' = 'Rwother' and j->'more'->'timing' = 'null'::jsonb and position('Rwtest' in j::text) = 0), false) then out := out || 'only the name they typed; none of the first one''s answers; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY THE NAME THEY TYPED; NONE OF THE FIRST ONE''S ANSWERS IS WRONG; '; end if;
  if coalesce(((select dismissed_at is null from public.report_signups where id = s2.id)), false) then out := out || 'opening it dismisses nothing; '; good := good + 1; else bad := bad + 1; out := out || 'OPENING IT DISMISSES NOTHING IS WRONG; '; end if;
  j := public.report_public_more(tk2, 'rw-net-2', '{"address": "9 Rwelse Road, Rwvale", "call": true, "consent": true, "timing": "year", "own": "no"}'); select * into l from public.leads where id = s.lead_id; select * into s2 from public.report_signups where id = s2.id;
  if coalesce((l.notes like 'Sales report, % not confirmed: another phone gave the email rw-new@example.com as Rwother Rwname. It gave the address 9 Rwelse Road, Rwvale, is thinking of moving in 6 to 12 months, doesn''t own a home in Dunedin, asked Tim to call them.' and l.notes not like E'%\n%'), false) then out := out || 'what a repeat gives is one line in the known lead''s notes; '; good := good + 1; else bad := bad + 1; out := out || 'WHAT A REPEAT GIVES IS ONE LINE IN THE KNOWN LEAD''S NOTES IS WRONG; '; end if;
  if coalesce((l.said not like '%Rwelse%' and l.kind = 'buyer' and l.property_id is null and not s2.consent and (select address = '' and timing = 'soon' and call_asked_at is null from public.report_signups where id = s.id) and not exists (select 1 from public.crm_tasks where lead_id = l.id and title like 'Call them%')), false) then out := out || 'and nothing else of theirs changes; '; good := good + 1; else bad := bad + 1; out := out || 'AND NOTHING ELSE OF THEIRS CHANGES IS WRONG; '; end if;
  if coalesce((j->>'call_new' = 'true' and j->>'lead_id' = l.id::text and j->'person'->>'repeat' = 'true' and j->'person'->'email' = 'null'::jsonb and j->'person'->>'email_typed' = 'rw-new@example.com'), false) then out := out || 'tim''s email about the call says it is not confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'TIM''S EMAIL ABOUT THE CALL SAYS IT IS NOT CONFIRMED IS WRONG; '; end if;
  if coalesce((j->'more' = '{"address": true, "timing": "year", "call": true, "consent": false, "wants": false, "own": "no", "away": null}'::jsonb), false) then out := out || 'their own page remembers it; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR OWN PAGE REMEMBERS IT IS WRONG; '; end if;
  perform public.report_public_more(tk2, 'rw-net-2', '{"address": "9 Rwelse Road, Rwvale", "timing": "year", "call": true}'); if coalesce(((select notes from public.leads where id = l.id) = l.notes), false) then out := out || 'the same again adds nothing; '; good := good + 1; else bad := bad + 1; out := out || 'THE SAME AGAIN ADDS NOTHING IS WRONG; '; end if;
  for n in 1 .. 14 loop perform public.report_public_more(tk2, 'rw-net-2', jsonb_build_object('address', n || ' Rwspam Road, Rwvale')); end loop;
  if coalesce(((select (length(notes) - length(replace(notes, 'not confirmed: ', ''))) / length('not confirmed: ') from public.leads where id = l.id) = 10), false) then out := out || 'at most ten lines a day; '; good := good + 1; else bad := bad + 1; out := out || 'AT MOST TEN LINES A DAY IS WRONG; '; end if;
  update public.leads set notes = 'Tim''s own words' where id = l.id;

  -- ── the emailed link is opened: on the same sign-up, person and lead ──
  j := public.report_public_report(mt, 'rw-net-4'); select * into s from public.report_signups where id = s.id;
  if coalesce((j->>'ok' = 'true' and jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->>'first_name' = 'Rwtest'), false) then out := out || 'the emailed link opens the report; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAILED LINK OPENS THE REPORT IS WRONG; '; end if;
  if coalesce((s.email = 'rw-new@example.com' and s.email_proven_at is not null and s.contact_id = c.id and s.lead_id = l.id), false) then out := out || 'the email is theirs now; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAIL IS THEIRS NOW IS WRONG; '; end if;
  if coalesce(((select got = 'given' from public.crm_contact_methods where contact_id = c.id and kind = 'email' and value_norm = 'rw-new@example.com')), false) then out := out || 'it is on their record; '; good := good + 1; else bad := bad + 1; out := out || 'IT IS ON THEIR RECORD IS WRONG; '; end if;
  if coalesce(((select said like '%Confirmed their email: rw-new@example.com.' and notes = 'Tim''s own words' from public.leads where id = l.id)), false) then out := out || 'and in the lead''s words; '; good := good + 1; else bad := bad + 1; out := out || 'AND IN THE LEAD''S WORDS IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id)->0; if coalesce((j->>'email' = 'rw-new@example.com' and j->'email_typed' = 'null'::jsonb and (select e->'email_typed' = 'null'::jsonb from jsonb_array_elements(public.agent_report_follow()) e where e->>'id' = s.id::text)), false) then out := out || 'not confirmed is gone from tim''s side; '; good := good + 1; else bad := bad + 1; out := out || 'NOT CONFIRMED IS GONE FROM TIM''S SIDE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', '', true);
  -- what the owner gives through the link, and the phone that typed the email (it may be a stranger's)
  j := public.report_public_texts(mt, 'rw-net-4', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9701"}'); lt := j->'send'->>'body';
  if coalesce((j->'texts'->>'mobile' = '029 9999 9701' and j->'texts'->>'state' = 'waiting' and j->'send'->>'to' = '+642999999701'), false) then out := out || 'the emailed link may give a mobile when none was given; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAILED LINK MAY GIVE A MOBILE WHEN NONE WAS GIVEN IS WRONG; '; end if;
  j := public.report_public_more(mt, 'rw-net-4', '{"address": "5 Rwhome Street, Rwvale", "timing": "watching", "own": "here", "away": "yes", "call": true, "consent": true}');
  if coalesce(((select consent and address = '5 Rwhome Street, Rwvale' from public.report_signups where id = s.id) and (select marketing_consent = 'opted_in' from public.crm_contacts where id = c.id) and j->'more'->>'consent' = 'true'), false) then out := out || 'and say yes to the market update; '; good := good + 1; else bad := bad + 1; out := out || 'AND SAY YES TO THE MARKET UPDATE IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-1');
  if coalesce((j->'more' = '{"address": false, "timing": null, "call": false, "consent": false, "wants": false, "off": false, "email": false}'::jsonb and j->'texts'->>'on' = 'false' and j->'texts'->>'state' = 'none' and j::text !~ '9701|Rwhome|rw-new@'), false) then out := out || 'the phone that typed the email is told none of it; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE THAT TYPED THE EMAIL IS TOLD NONE OF IT IS WRONG; '; end if;
  j := public.report_public_texts(tk, 'rw-net-1', '{"stop": true}'); if coalesce((j->>'ok' = 'true' and position('9701' in j::text) = 0 and (select status = 'waiting' from public.report_texts where signup_id = s.id)), false) then out := out || 'it cannot stop their texts; '; good := good + 1; else bad := bad + 1; out := out || 'IT CANNOT STOP THEIR TEXTS IS WRONG; '; end if;
  if coalesce((public.report_public_texts(tk, 'rw-net-1', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9702"}')->>'reason' = 'off'), false) then out := out || 'nor change them; '; good := good + 1; else bad := bad + 1; out := out || 'NOR CHANGE THEM IS WRONG; '; end if;
  j := public.report_public_texts(tk, 'rw-net-1', '{"call": true}'); if coalesce((j->'mobile' = 'null'::jsonb and position('9701' in j::text) = 0), false) then out := out || 'nor learn the number by asking for a call; '; good := good + 1; else bad := bad + 1; out := out || 'NOR LEARN THE NUMBER BY ASKING FOR A CALL IS WRONG; '; end if;
  if coalesce((public.report_public_texts(tk, 'rw-net-1', '{"call": true, "mobile": "029 9999 9703"}')->>'mobile' = '029 9999 9703' and (select count(*) = 1 from public.report_texts where signup_id = s.id)), false) then out := out || 'a call asks on the number typed there, kept nowhere; '; good := good + 1; else bad := bad + 1; out := out || 'A CALL ASKS ON THE NUMBER TYPED THERE, KEPT NOWHERE IS WRONG; '; end if;
  j := public.report_public_more(tk, 'rw-net-1', '{"consent": true, "timing": "watching"}'); if coalesce((j->'more'->>'timing' = 'watching' and j->'more'->>'consent' = 'false' and j->'more'->>'address' = 'false'), false) then out := out || 'it sees again only what it now says itself; '; good := good + 1; else bad := bad + 1; out := out || 'IT SEES AGAIN ONLY WHAT IT NOW SAYS ITSELF IS WRONG; '; end if;
  code := substring(lt from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((select id from public.text_log where ref_kind = 'report_texts' and to_norm = '+642999999701'), 'rw-1', null);
  j := public.report_public_text_open(code, 'rw-net-5'); if coalesce((j->>'ok' = 'true' and j->>'token' = mt and j->'texts'->>'mobile' = '029 9999 9701' and j->'texts'->>'state' = 'on'), false) then out := out || 'their text''s link opens with their own code; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR TEXT''S LINK OPENS WITH THEIR OWN CODE IS WRONG; '; end if;
  if coalesce(((select count(*) = 1 from public.crm_contact_methods where contact_id = c.id and kind = 'mobile' and value_norm = '02999999701')), false) then out := out || 'and the checked number goes on their record; '; good := good + 1; else bad := bad + 1; out := out || 'AND THE CHECKED NUMBER GOES ON THEIR RECORD IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-1'); if coalesce((j->'texts'->>'state' = 'none' and position('9701' in j::text) = 0), false) then out := out || 'the phone still hears nothing; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE STILL HEARS NOTHING IS WRONG; '; end if;

  -- ── a phone that opens its own emailed link sees everything ──
  s3 := null; select * into s3 from public.report_signups where email_ask = 'rw-fresh@example.com'; tk2 := j2->>'phone'; mt := j2->>'token';
  j := public.report_public_texts(tk2, 'rw-net-3', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9704"}');
  if coalesce((j->'texts'->>'mobile' = '029 9999 9704' and j->'send' <> 'null'::jsonb), false) then out := out || 'the mobile is asked inside the report; '; good := good + 1; else bad := bad + 1; out := out || 'THE MOBILE IS ASKED INSIDE THE REPORT IS WRONG; '; end if;
  j := public.report_public_report(mt, 'rw-net-6'); if coalesce((j->'texts'->>'hidden' = 'true' and j->'texts'->'mobile' = 'null'::jsonb and position('9704' in j::text) = 0), false) then out := out || 'the emailed link never shows a mobile typed on the phone; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAILED LINK NEVER SHOWS A MOBILE TYPED ON THE PHONE IS WRONG; '; end if;
  if coalesce((public.report_public_report(tk2, 'rw-net-3')->'more'->>'email' = 'false'), false) then out := out || 'opened elsewhere, the phone is not told; '; good := good + 1; else bad := bad + 1; out := out || 'OPENED ELSEWHERE, THE PHONE IS NOT TOLD IS WRONG; '; end if;
  j := public.report_public_report_kept(mt, 'rw-net-3', tk2); if coalesce((j->>'mine' = 'true' and j->'texts'->>'mobile' = '029 9999 9704'), false) then out := out || 'opened on the phone itself: it keeps its own code and number; '; good := good + 1; else bad := bad + 1; out := out || 'OPENED ON THE PHONE ITSELF: IT KEEPS ITS OWN CODE AND NUMBER IS WRONG; '; end if;
  j := public.report_public_report(tk2, 'rw-net-3'); if coalesce((j->'more'->>'email' = 'true' and not (j ? 'mail')), false) then out := out || 'and is confirmed from then on; '; good := good + 1; else bad := bad + 1; out := out || 'AND IS CONFIRMED FROM THEN ON IS WRONG; '; end if;
  perform public.report_public_more(tk2, 'rw-net-3', '{"consent": true}'); if coalesce(((select consent from public.report_signups where id = s3.id)), false) then out := out || 'so it may say yes to the market update; '; good := good + 1; else bad := bad + 1; out := out || 'SO IT MAY SAY YES TO THE MARKET UPDATE IS WRONG; '; end if;
  j := public.report_public_report_kept(tk, 'rw-net-1', tk); if coalesce(((select not 'same' = any (mail_gave) from public.report_signups where id = s.id)), false) then out := out || 'the phone''s own code alone proves nothing; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE''S OWN CODE ALONE PROVES NOTHING IS WRONG; '; end if;

  -- ── someone on record has the email: never matched, asked once the link is opened ──
  insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwtest Rwclient', 'Rwtest Rwclient', 'Rwtest', 'Rwclient', 'rw', 'unknown') returning id into cid;
  perform public.lead_method(cid, 'email', 'rw-client@example.com', null, 'given', null, null);
  insert into public.leads (kind, place, came_from, said, created_by) values ('buyer', '', 'Dunedin sales report, online', 'Rw words', 'rw') returning id into lid; update public.leads set contact_id = cid where id = lid; perform public.lead_people_put(lid, cid, 'buyer', true);
  select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid)) into snap;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwclient', 'email', 'rw-client@example.com', 'stamp', stamp), 'rw-net-7');
  select * into s from public.report_signups where id = (j->>'id')::uuid; select * into pl from public.person_links where source = 'lead' and source_id = s.lead_id;
  if coalesce((s.contact_id <> cid and s.lead_id <> lid and s.repeat_of is null), false) then out := out || 'a client''s email, typed: a new person and a lead of their own; '; good := good + 1; else bad := bad + 1; out := out || 'A CLIENT''S EMAIL, TYPED: A NEW PERSON AND A LEAD OF THEIR OWN IS WRONG; '; end if;
  if coalesce((pl.matched_by = 'new' and pl.doubt_contact_id = cid and pl.doubt like 'Same name as %' and pl.doubt not like '%email%'), false) then out := out || 'only the name is asked about, as for any new person; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY THE NAME IS ASKED ABOUT, AS FOR ANY NEW PERSON IS WRONG; '; end if;
  if coalesce((snap = (select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid)))), false) then out := out || 'the client and their lead are untouched; '; good := good + 1; else bad := bad + 1; out := out || 'THE CLIENT AND THEIR LEAD ARE UNTOUCHED IS WRONG; '; end if;
  perform public.report_public_more(j->>'phone', 'rw-net-7', '{"address": "7 Rwclient Street, Rwvale"}');
  if coalesce(((select kind = 'seller' from public.leads where id = s.lead_id) and exists (select 1 from public.crm_property_links where contact_id = s.contact_id and role = 'owner') and not exists (select 1 from public.crm_property_links where contact_id = cid)), false) then out := out || 'an address typed is the new person''s, never the client''s; '; good := good + 1; else bad := bad + 1; out := out || 'AN ADDRESS TYPED IS THE NEW PERSON''S, NEVER THE CLIENT''S IS WRONG; '; end if;
  j2 := public.report_public_report(j->>'token', 'rw-net-8'); select * into pl from public.person_links where source = 'lead' and source_id = s.lead_id;
  if coalesce((pl.doubt like 'Same name and the same email as %' and pl.doubt_contact_id = cid and (select count(*) = 2 from public.crm_contact_methods where kind = 'email' and value_norm = 'rw-client@example.com')), false) then out := out || 'once the link is opened: same person?, with the email; '; good := good + 1; else bad := bad + 1; out := out || 'ONCE THE LINK IS OPENED: SAME PERSON?, WITH THE EMAIL IS WRONG; '; end if;
  if coalesce((snap = (select md5((select to_jsonb(x)::text from public.crm_contacts x where x.id = cid) || (select to_jsonb(x)::text from public.leads x where x.id = lid) || (select string_agg(to_jsonb(x)::text, '|') from public.crm_contact_methods x where x.contact_id = cid)))), false) then out := out || 'and still nothing of the client''s has changed; '; good := good + 1; else bad := bad + 1; out := out || 'AND STILL NOTHING OF THE CLIENT''S HAS CHANGED IS WRONG; '; end if;
  -- after Tim's "Same person", what the phone types changes no person
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve(pl.id, true); perform set_config('request.jwt.claims', '', true);
  select * into s from public.report_signups where id = s.id; select * into c from public.crm_contacts where id = cid;
  j3 := public.report_public_more(j->>'phone', 'rw-net-7', '{"timing": "soon", "consent": true}');
  if coalesce(((select marketing_consent from public.crm_contacts where id = cid) = c.marketing_consent and not exists (select 1 from public.crm_profiles where contact_id = cid and timeframe = 'Next 6 months')), false) then out := out || 'joined by tim: the phone''s answers touch neither record; '; good := good + 1; else bad := bad + 1; out := out || 'JOINED BY TIM: THE PHONE''S ANSWERS TOUCH NEITHER RECORD IS WRONG; '; end if;
  j3 := public.report_public_more(j->>'token', 'rw-net-8', '{"consent": true}'); if coalesce(((select marketing_consent from public.crm_contacts where id = cid) = 'opted_in'), false) then out := out || 'the emailed link''s yes does count; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAILED LINK''S YES DOES COUNT IS WRONG; '; end if;

  -- joined by Tim before the link was opened: the email goes on the record he kept
  insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwtest Rwjoin', 'Rwtest Rwjoin', 'Rwtest', 'Rwjoin', 'rw', 'unknown') returning id into cid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoin', 'email', 'rw-join@example.com', 'stamp', stamp), 'rw-net-9'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = s.lead_id), true); perform set_config('request.jwt.claims', '', true);
  perform public.report_public_report(j->>'token', 'rw-net-10'); select * into s from public.report_signups where id = s.id;
  if coalesce((s.contact_id = cid and s.email = 'rw-join@example.com' and exists (select 1 from public.crm_contact_methods where contact_id = cid and value_norm = 'rw-join@example.com')), false) then out := out || 'same person first, then the link: the email goes on the record kept; '; good := good + 1; else bad := bad + 1; out := out || 'SAME PERSON FIRST, THEN THE LINK: THE EMAIL GOES ON THE RECORD KEPT IS WRONG; '; end if;

  -- ── sign-ups from before: as they were ──
  insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash) select x, public.report_token_hash(public.report_token(x)), 'Rwtest', 'Rwold', 'rw-old@example.com', '029 9999 9710', '02999999710', 'online', repeat('b', 64) from (select gen_random_uuid() x) y returning * into s;
  tk := public.report_token(s.id); j := public.report_public_report(tk, 'rw-net-11'); select * into s from public.report_signups where id = s.id;
  if coalesce((j->>'ok' = 'true' and jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->'texts'->>'mobile' = '029 9999 9710' and s.lead_id is not null and s.instant_at is null), false) then out := out || 'an old emailed link opens as it did; '; good := good + 1; else bad := bad + 1; out := out || 'AN OLD EMAILED LINK OPENS AS IT DID IS WRONG; '; end if;
  perform public.report_public_more(tk, 'rw-net-11', '{"consent": true, "timing": "soon"}'); if coalesce(((select consent and mail_gave = '{}' from public.report_signups where id = s.id)), false) then out := out || 'and its yes counts; '; good := good + 1; else bad := bad + 1; out := out || 'AND ITS YES COUNTS IS WRONG; '; end if;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwold', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-12'); select * into s2 from public.report_signups where id = (j->>'id')::uuid;
  if coalesce((s2.repeat_of = s.id and j->>'token' = tk and j->>'phone' <> tk and position('9710' in public.report_public_report(j->>'phone', 'rw-net-12')::text) = 0), false) then out := out || 'their email typed again: their own link by email, nothing of theirs on the phone; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR EMAIL TYPED AGAIN: THEIR OWN LINK BY EMAIL, NOTHING OF THEIRS ON THE PHONE IS WRONG; '; end if;
  -- "Use a different email" on a repeat: a sign-up of its own when no one has it
  perform public.report_public_texts(j->>'phone', 'rw-net-12', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9711"}');
  if coalesce(((select notes like '%It gave the mobile 029 9999 9711 for sale texts, not checked yet.' from public.leads where id = s.lead_id)), false) then out := out || 'a mobile given on a repeat is a line for tim; '; good := good + 1; else bad := bad + 1; out := out || 'A MOBILE GIVEN ON A REPEAT IS A LINE FOR TIM IS WRONG; '; end if;
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com'); select * into s2 from public.report_signups where id = s2.id;
  if coalesce((j2->>'now' = 'true' and j2->>'send' = 'true' and j2->>'email' = 'rw-mine@example.com' and s2.repeat_of is null and s2.lead_id is not null and s2.lead_id <> s.lead_id and s2.token_hash = public.report_token_hash(j->>'phone')), false) then out := out || 'a different email on a repeat: a lead of its own, the same phone code; '; good := good + 1; else bad := bad + 1; out := out || 'A DIFFERENT EMAIL ON A REPEAT: A LEAD OF ITS OWN, THE SAME PHONE CODE IS WRONG; '; end if;
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-old@example.com'); select * into s2 from public.report_signups where id = s2.id;
  if coalesce((j2->>'now' = 'true' and s2.repeat_of is null and s2.email_ask = 'rw-old@example.com' and j2->>'token' = public.report_email_token(s2.id, 'rw-old@example.com')), false) then out := out || 'a lead that already is one stays one, whatever email it then gives; '; good := good + 1; else bad := bad + 1; out := out || 'A LEAD THAT ALREADY IS ONE STAYS ONE, WHATEVER EMAIL IT THEN GIVES IS WRONG; '; end if;
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com'); j2 := public.report_public_text_email(j->>'phone', 'rw-net-12', 'rw-mine@example.com');
  if coalesce((j2->>'reason' = 'too_many_emails'), false) then out := out || 'three a day from one report; '; good := good + 1; else bad := bad + 1; out := out || 'THREE A DAY FROM ONE REPORT IS WRONG; '; end if;
  begin perform public.report_public_text_email(j->>'phone', 'rw-net-12', 'not an email'); bad := bad + 1; out := out || 'AN EMAIL THAT IS NOT ONE WAS ALLOWED; '; exception when others then if position('Please check your email address' in sqlerrm) > 0 then out := out || 'an email that is not one: refused; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL THAT IS NOT ONE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- a repeat moved to another email someone has, and one whose lead Tim deleted
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwmove', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-13');
  j2 := public.report_public_text_email(j->>'phone', 'rw-net-13', 'rw-new@example.com'); if coalesce(((select repeat_of from public.report_signups where id = (j->>'id')::uuid) = (select id from public.report_signups where email = 'rw-new@example.com') and j2->>'token' = public.report_email_token((select id from public.report_signups where email = 'rw-new@example.com'), 'rw-new@example.com')), false) then out := out || 'a repeat follows the email it gives; '; good := good + 1; else bad := bad + 1; out := out || 'A REPEAT FOLLOWS THE EMAIL IT GIVES IS WRONG; '; end if;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjunk', 'email', 'rw-junk@example.com', 'stamp', stamp), 'rw-net-14');
  update public.report_signups set lead_id = null where id = (j->>'id')::uuid;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwreal', 'email', 'rw-junk@example.com', 'stamp', stamp), 'rw-net-15'); if coalesce(((select repeat_of is null and lead_id is not null from public.report_signups where id = (j2->>'id')::uuid)), false) then out := out || 'an email whose unconfirmed lead was deleted makes a new lead; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL WHOSE UNCONFIRMED LEAD WAS DELETED MAKES A NEW LEAD IS WRONG; '; end if;

  -- ── a sale text's sign-up gives its email: the report opens at once, the link still proves it ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtexter', 'mobile', '029 9999 9720', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-16');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rw-2', null);
  j := public.report_public_text_open(code, 'rw-net-16'); tk := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-16');
  if coalesce((j->>'open' = 'false' and j2->>'limited' = 'true' and not (j2 ? 'rows')), false) then out := out || 'behind the wall until an email is given; '; good := good + 1; else bad := bad + 1; out := out || 'BEHIND THE WALL UNTIL AN EMAIL IS GIVEN IS WRONG; '; end if;
  j2 := public.report_public_text_email(tk, 'rw-net-16', 'rw-texter@example.com'); mt := j2->>'token'; j3 := public.report_public_report(tk, 'rw-net-16'); select * into s from public.report_signups where email_ask = 'rw-texter@example.com';
  if coalesce((j2->>'now' = 'true' and j2->>'send' = 'true' and jsonb_array_length(j3->'rows') > 0 and j3->'mail'->>'to' = 'rw-texter@example.com' and j3->'texts'->>'mobile' = '029 9999 9720' and s.email is null), false) then out := out || 'given: the whole report, at once; '; good := good + 1; else bad := bad + 1; out := out || 'GIVEN: THE WHOLE REPORT, AT ONCE IS WRONG; '; end if;
  update public.report_signups set email_asked_at = now() - interval '40 days' where id = s.id; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  if coalesce(((select email_ask is not null from public.report_signups where id = s.id) and public.report_public_report(mt, 'rw-net-17')->>'ok' = 'true'), false) then out := out || 'its link does not stop after 30 days; '; good := good + 1; else bad := bad + 1; out := out || 'ITS LINK DOES NOT STOP AFTER 30 DAYS IS WRONG; '; end if;
  if coalesce(((select email = 'rw-texter@example.com' from public.report_signups where id = s.id) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = 'rw-texter@example.com')), false) then out := out || 'on the same person and lead; '; good := good + 1; else bad := bad + 1; out := out || 'ON THE SAME PERSON AND LEAD IS WRONG; '; end if;

  -- ── the robot guard, the limits and the clean-up ──
  select count(*) into n from public.report_signups;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbot', 'email', 'rw-bot@example.com', 'stamp', stamp), 'rw-net-18', true);
  if coalesce((j->>'reason' = 'spam' and (select count(*) from public.report_signups) = n), false) then out := out || 'a robot: nothing kept; '; good := good + 1; else bad := bad + 1; out := out || 'A ROBOT: NOTHING KEPT IS WRONG; '; end if;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbad', 'email', 'a@b', 'stamp', stamp), 'rw-net-19'); bad := bad + 1; out := out || 'A BAD EMAIL WAS ALLOWED; '; exception when others then if position('Please check your email address' in sqlerrm) > 0 then out := out || 'a bad email: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A BAD EMAIL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  for n in 1 .. 4 loop j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwcap', 'email', 'rw-cap@example.com', 'stamp', stamp), 'rw-net-2' || n); end loop;
  if coalesce((j->>'ok' = 'true' and j->>'send' = 'false' and j->>'reason' = 'already_sent' and length(j->>'phone') = 43 and public.report_public_report(j->>'phone', 'rw-net-24')->>'ok' = 'true'), false) then out := out || 'a fourth email a day to one address is not sent; the report still opens; '; good := good + 1; else bad := bad + 1; out := out || 'A FOURTH EMAIL A DAY TO ONE ADDRESS IS NOT SENT; THE REPORT STILL OPENS IS WRONG; '; end if;
  for n in 1 .. 6 loop j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnet', 'email', 'rw-net' || n || '@example.com', 'stamp', stamp), 'rw-net-30'); end loop; if coalesce((j->>'reason' = 'busy_network'), false) then out := out || 'five sign-ups in ten minutes from one place; '; good := good + 1; else bad := bad + 1; out := out || 'FIVE SIGN-UPS IN TEN MINUTES FROM ONE PLACE IS WRONG; '; end if;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwgone', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-31');
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwstay', 'email', 'rw-old@example.com', 'stamp', stamp), 'rw-net-32');
  update public.report_signups set created_at = now() - interval '31 days', last_opened_at = case when last_name = 'Rwstay' then now() - interval '29 days' end where last_name in ('Rwgone', 'Rwstay');
  perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  if coalesce((not exists (select 1 from public.report_signups where last_name = 'Rwgone') and exists (select 1 from public.report_signups where last_name = 'Rwstay') and exists (select 1 from public.report_signups where email = 'rw-old@example.com')), false) then out := out || 'a repeat not visited for 30 days goes; one visited stays, and so does the sign-up itself; '; good := good + 1; else bad := bad + 1; out := out || 'A REPEAT NOT VISITED FOR 30 DAYS GOES; ONE VISITED STAYS, AND SO DOES THE SIGN-UP ITSELF IS WRONG; '; end if;
  if coalesce((public.report_public_report(j->>'phone', 'rw-net-31')->>'reason' = 'closed'), false) then out := out || 'its code then opens nothing; '; good := good + 1; else bad := bad + 1; out := out || 'ITS CODE THEN OPENS NOTHING IS WRONG; '; end if;

  -- ── what the table itself refuses ──
  begin insert into public.report_signups (token_hash, first_name, last_name, via, net_hash) values (repeat('a', 64), 'Rwtest', 'Rwnone', 'online', repeat('b', 64)); bad := bad + 1; out := out || 'A FORM SIGN-UP WITH NO EMAIL AT ALL WAS ALLOWED; '; exception when others then if position('report_signups_reach_check' in sqlerrm) > 0 then out := out || 'a form sign-up with no email at all: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A FORM SIGN-UP WITH NO EMAIL AT ALL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin update public.report_signups set lead_id = lid where last_name = 'Rwstay'; bad := bad + 1; out := out || 'A REPEAT WITH A LEAD WAS ALLOWED; '; exception when others then if position('report_signups_instant_check' in sqlerrm) > 0 then out := out || 'a repeat with a lead: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A REPEAT WITH A LEAD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.report_signup_join((select id from public.report_signups where last_name = 'Rwstay')); bad := bad + 1; out := out || 'JOINING A REPEAT WAS ALLOWED; '; exception when others then if position('A repeat has no lead' in sqlerrm) > 0 then out := out || 'joining a repeat: refused; '; good := good + 1; else bad := bad + 1; out := out || 'JOINING A REPEAT FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  out := case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
