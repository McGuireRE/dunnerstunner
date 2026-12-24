-- Rollback test for migration 078 (tests/text-signup-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS or "false" mean something was
-- wrong; the first line counts them. Everything it adds is invented (people named Rbtest, emails at example.com, suburbs Rbvale, Rbhill
-- and Rbdale, mobiles 029 9999 98xx). It turns texting on inside the block only. Nothing is texted or emailed: the database only hands
-- texts to the door, which never sees these. It prints true or false only. It locks the sign-ups' table and the settings row while it
-- runs (a few seconds). On live: run it at a quiet time, away from 10am (when the day's texts go) and from each quarter hour (:00, :15, :30
-- and :45, when the replies are read and a STOP is taken): five minutes past one is a good time. It waits at most 3 seconds for any lock,
-- then stops with everything as it was ("canceling statement due to lock timeout"): run it again a few minutes later.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; v text; good text; code text; r record; s public.report_signups; s2 public.report_signups; q public.report_texts; q2 public.report_texts; l public.leads; c public.crm_contacts;
  today date := (now() at time zone 'Pacific/Auckland')::date; n int; t0 timestamptz; sid uuid; cid uuid; cid2 uuid; lid uuid; tk text; snap text; snap2 text; pl text; pl2 public.person_links; mark text; h1 uuid; h2 uuid; h3 uuid; tk2 text; tk3 text;
  nineteen text[] := array['report_public_signup', 'report_public_texts', 'report_signup_join', 'report_public_more', 'report_public_open', 'report_public_report', 'report_text_cap', 'report_text_proven',
    'report_texts_run', 'text_log_result', 'agent_report_relab_tick', 'agent_report_signups', 'agent_report_waiting', 'report_by_token', 'report_public_photos', 'report_public_text_open', 'report_text_sales', 'report_texts_ask', 'report_text_link'];
  helpers text[] := array['report_signup_guard', 'report_names_check', 'report_tag_clean', 'report_text_pick', 'report_texts_limit', 'report_texts_used', 'report_texts_mark', 'report_text_already',
    'report_text_first', 'report_text_first_ok', 'report_call_open', 'report_signup_reach', 'report_email_proven', 'report_text_checked', 'report_signup_wall', 'report_signup_email', 'report_email_token', 'report_texts_shown', 'report_texts_page', 'report_email_ok', 'report_text_page_stopped', 'report_text_stop_mark', 'report_text_last_stop'];
  doors text[] := array['report_public_text_signup', 'report_texts_tell', 'report_public_text_email', 'report_texts_refused', 'report_public_report_kept'];
  tims text[] := array['agent_report_text_start'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  link text := 'https://portal.dunnerstunner.co.nz/sales-report/?s='; tail text := ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; pol_before text; pol_after text; signups_before text; signups_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);   -- first, for this block only: never sit in front of a sign-up, a STOP or Tim
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  -- the nineteen it changes must be exactly the bodies 078 was written from: stop at once if not
  if exists (select 1 from (values ('agent_report_relab_tick', '4c27699405eb9ad62f502b4b977d5bc6'), ('agent_report_signups', 'b5e82f8182777729d1537dcefff73369'), ('agent_report_waiting', 'e7e5855b9da9f7f0fbf95eb523ee03c2'), ('report_public_more', '5a5ff07467c44419ed29a7a86c0ff499'), ('report_public_open', '7db4a233f5b64a54046b9a76978e2a31'), ('report_public_report', '8b5e4f57974349155b1be4d80f353b4f'), ('report_public_signup', 'e8813d29417a4753c65edf8314cf75dd'), ('report_public_texts', 'ac9e33f5791cbb33cde864f6cde22520'), ('report_signup_join', 'b04893b52a24cbc3711f909ac65a987e'), ('report_text_cap', 'aba73b9cd77621e85a5f7b41379c93f9'), ('report_text_proven', 'd161ef0c634bf3f1046065c7e8d7ac12'), ('report_texts_run', '54cacdd1fa43d59193166f239b5a1168'), ('text_log_result', '60a94402b7f34486ac65d4ae274c49cb'), ('report_by_token', 'af440257d9b8596aadd9f98cbb436dcc'), ('report_public_photos', 'b2424257c657cc832a3d3f307c00a68e'), ('report_public_text_open', 'ea174720c67f3dea202c2a131d1f8240'), ('report_text_sales', '9016764fdf867f5262bc60b02b719e2a'), ('report_texts_ask', 'c8a927a3634399e5c09560d7e8e9185c'), ('report_text_link', '9df2cd1feed3cedeb671a1fc623f29ea')) x(n, m)
      where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 078 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(helpers || doors || tims)) then raise exception 'STOPPED: 078 is here already'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(nineteen);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(nineteen);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_before from pg_policies x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into signups_before from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_before;

  alter table public.report_signups add column if not exists way_in text not null default 'report';
alter table public.report_signups drop constraint if exists report_signups_way_in_check;
alter table public.report_signups add constraint report_signups_way_in_check check (way_in in ('report', 'texts_page', 'texts_panel'));
alter table public.report_signups alter column email drop not null;
alter table public.report_signups drop constraint if exists report_signups_reach_check;
alter table public.report_signups add constraint report_signups_reach_check check (email is not null or (way_in <> 'report' and mobile is not null and mobile_norm is not null));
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
alter table public.offer_hits drop constraint if exists offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind in ('info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change', 'report_info',
  'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide', 'report_texts', 'report_text_open',
  'report_text_cap', 'report_text_warn', 'report_text_refused'));

create or replace function public.report_signup_wall(s public.report_signups) returns boolean language sql immutable set search_path = public as $$
  select s.email is null and s.email_proven_at is null
$$;
create or replace function public.report_signup_email(s public.report_signups) returns text language sql immutable set search_path = public as $$
  select coalesce(s.email, case when s.email_proven_at is not null then s.email_ask end)
$$;
create or replace function public.report_email_ok(em text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(length(em) <= 254 and em ~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$', false)
$$;
create or replace function public.report_email_token(p_id uuid, p_email text) returns text language sql stable security definer set search_path = public as $$
  select rtrim(translate(encode(extensions.hmac(p_id::text || ':' || p_email || ':sales-report-email', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '+/', '-_'), '=')
$$;
create or replace function public.report_by_token(p_token text) returns public.report_signups language sql stable security definer set search_path = public as $$
  select s.* from public.report_signups s where coalesce(p_token, '') ~ '^[A-Za-z0-9_-]{43}$'
    and (s.token_hash = public.report_token_hash(p_token) or (s.email_token_hash = public.report_token_hash(p_token) and s.email_proven_at is not null))   -- 078
$$;
create or replace function public.report_texts_shown(p_token text, s public.report_signups) returns jsonb language sql stable security definer set search_path = public as $$
  select x || case when s.token_hash = public.report_token_hash(p_token) then '{}'::jsonb else jsonb_build_object('mobile', null, 'call_mobile', null, 'hidden', true) end from public.report_texts_state(s.id) x
$$;

create or replace function public.report_signup_guard(n text, nw text, p_stamp text, p_spam boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare age interval;
begin
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null
   where id = any (array(select x.id from public.report_signups x where x.email_proven_at is null and x.email_asked_at < now() - interval '30 days' for update skip locked));   -- (once, not for each row)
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
end $$;

create or replace function public.report_names_check(fn text, ln text) returns void language plpgsql immutable set search_path = public as $$
begin
  if fn = '' or ln = '' then raise exception 'Please add your first and last name'; end if;
  if length(fn) > 60 or length(ln) > 60 or fn !~ '^[[:alpha:]][[:alpha:] .''-]*$' or ln !~ '^[[:alpha:]][[:alpha:] .''-]*$' then raise exception 'Please check your name: letters only'; end if;
  if length(regexp_replace(fn, '[^[:alpha:]]', '', 'g')) < 2 or length(regexp_replace(ln, '[^[:alpha:]]', '', 'g')) < 2 then raise exception 'Please write your first and last name in full'; end if;   -- 071
end $$;
create or replace function public.report_tag_clean(t text) returns text language sql immutable set search_path = public as $$
  select case when lower(coalesce(t, '')) ~ '^[a-z0-9-]{0,30}$' then lower(coalesce(t, '')) else '' end
$$;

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
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;   -- 078: the same check, shared
  mn := case when mo = '' then null else public.crm_norm_value('mobile', mo) end;   -- 071: the form no longer asks for a mobile (an old page may still send one)
  if mo <> '' and (length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$') then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;   -- 071: only when one is sent
  mo := nullif(mo, '');   -- 071
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := public.report_tag_clean(p->>'tag');   -- 078: shared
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
  return jsonb_build_object('ok', true, 'send', true, 'id', s.id, 'token', case when s.email_token_hash is null then public.report_token(s.id) else public.report_email_token(s.id, s.email_ask) end,
    'first_name', s.first_name, 'email', s.email,
    'contact', public.report_look()->'contact');
end $function$;

create or replace function public.report_text_pick(p jsonb, p_have text[]) returns text[] language plpgsql security definer set search_path = public as $$
declare rows_ jsonb; ents text[];
begin
  perform public.report_cache_fresh();
  select c2.rows into rows_ from public.report_cache c2 where c2.id = 1;
  if jsonb_typeof(p->'suburbs') = 'array' then
    if jsonb_array_length(p->'suburbs') > 200 then raise exception 'Please choose a suburb from the list'; end if;
    select array_agg(q.v order by q.o) into ents from (select btrim(x.v) v, min(x.o) o from jsonb_array_elements_text(p->'suburbs') with ordinality x(v, o) group by 1) q;
  else
    ents := array[btrim(coalesce(p->>'suburb', ''))];
  end if;
  if coalesce(cardinality(ents), 0) = 0 or not (ents <@ (public.report_text_entries(rows_) || coalesce(p_have, '{}'))) or array_position(ents, null) is not null then raise exception 'Please choose a suburb from the list'; end if;
  return ents;
end $$;

create or replace function public.report_texts_limit() returns int language sql immutable set search_path = public as $$ select 200 $$;
create or replace function public.report_texts_used(p_window interval) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.text_log where created_at > now() - p_window and status in ('queued', 'sent', 'unknown')
$$;
create or replace function public.report_text_cap(p_window interval) returns jsonb language plpgsql security definer set search_path = public as $$
declare t jsonb;
begin
  if public.report_texts_used(p_window) < public.report_texts_limit() then return null; end if;
  t := public.report_texts_mark('cap');
  return jsonb_build_object('tell_tim', t is not null) || coalesce(t, '{}'::jsonb);
end $$;
create or replace function public.report_text_cap() returns jsonb language sql security definer set search_path = public as $$ select public.report_text_cap(interval '1 day') $$;
create or replace function public.report_texts_mark(p_kind text) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := case p_kind when 'warn' then 'report_text_warn' when 'refused' then 'report_text_refused' else 'report_text_cap' end;
begin
  perform pg_advisory_xact_lock(hashtext('report-text-cap'));
  if public.offer_hit_count(k, null, null, case when p_kind = 'refused' then interval '23 hours 30 minutes' else interval '1 day' end) > 0
     or (p_kind = 'warn' and public.offer_hit_count('report_text_cap', null, null, interval '1 day') > 0) then return null; end if;
  perform public.report_hit(k, 'site');
  return jsonb_build_object('tell_tim', true, 'tell', p_kind, 'limit', public.report_texts_limit(), 'used', public.report_texts_used(interval '1 day'),
    'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
end $$;
create or replace function public.report_texts_tell() returns jsonb language plpgsql security definer set search_path = public as $$
declare n int := public.report_texts_used(interval '1 day'); lim int := public.report_texts_limit();
begin
  if n < lim * 4 / 5 then return jsonb_build_object('tell_tim', false); end if;
  return coalesce(public.report_texts_mark(case when n >= lim then 'cap' else 'warn' end), jsonb_build_object('tell_tim', false));
end $$;

create or replace function public.report_texts_refused() returns jsonb language sql security definer set search_path = public as $$
  select coalesce(public.report_texts_mark('refused') || jsonb_build_object('refused', (select count(*) from public.text_log
    where ref_kind = 'report_texts' and status = 'failed' and created_at > now() - interval '1 day' and coalesce(error, '') not like 'Not sent:%')), jsonb_build_object('tell_tim', false))
$$;

create or replace function public.report_text_link(p_code text) returns text language sql immutable set search_path = public as $$
  select 'https://portal.dunnerstunner.co.nz/sales-report/?s=' || p_code
$$;
create or replace function public.report_text_page_stopped(p_e164 text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'stopped' and x.checked_at is not null)
$$;

create or replace function public.report_text_stop_mark(p_e164 text, p_stopped_at timestamptz) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce(extract(epoch from p_stopped_at)::text, '') || ':' || coalesce((select string_agg(g.id::text, ',' order by g.id) from public.text_log g
    where (g.status = 'note' and g.purpose = 'stop' and g.to_norm = p_e164)
       or (g.status = 'reply' and public.report_text_stop_words(g.body) is not null
           and (g.to_norm = p_e164 or g.reply_to in (select o.id from public.text_log o where o.to_norm = p_e164)))), ''))
$$;

create or replace function public.report_text_last_stop(p_e164 text, p_stopped_at timestamptz) returns timestamptz language sql stable security definer set search_path = public as $$
  select greatest(p_stopped_at, (select max(g.created_at) from public.text_log g
    where (g.status = 'note' and g.purpose = 'stop' and g.to_norm = p_e164)
       or (g.status = 'reply' and public.report_text_stop_words(g.body) is not null
           and (g.to_norm = p_e164 or g.reply_to in (select o.id from public.text_log o where o.to_norm = p_e164)))))
$$;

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
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  if s.token_hash is distinct from public.report_token_hash(p_token) then hid := jsonb_build_object('hidden', true); end if;   -- 078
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

create or replace function public.report_text_already(p_entries text[], p_link text) returns text language sql stable set search_path = public as $$
  select 'You''re already getting home sale texts in ' || public.report_text_names(p_entries) || '. Change your suburbs here: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$$;

create or replace function public.report_public_text_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); fn text; ln text; mo text; mn text; e164 text; ents text[]; g jsonb; act text := 'none'; code text; snd jsonb; cap jsonb; nid uuid;
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;
  s public.report_signups; r public.report_texts;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  g := public.report_signup_guard(n, nw, p->>'stamp', p_spam);
  if g is not null then return g; end if;
  if not coalesce((select texts_on from public.offer_settings limit 1), false) or public.report_texts_held() then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  fn := public.report_name_clean(p->>'first_name'); ln := public.report_name_clean(p->>'last_name');
  perform public.report_names_check(fn, ln);
  mo := btrim(coalesce(p->>'mobile', '')); e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  mn := '0' || substr(e164, 4);   -- as crm_norm_value keeps it (02...), however it was typed
  ents := public.report_text_pick(p, null);
  perform public.report_hit('report_signup', n);
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  perform pg_advisory_xact_lock(hashtext('report-text-signup:' || e164));   -- one at a time for a number
  if not public.text_stopped(e164) then
    select * into r from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = e164 and x.status = 'checked' order by x.checked_at desc, x.id limit 1;
    if r.id is not null then
      if not exists (select 1 from public.text_log x where x.to_norm = e164 and x.ref_kind = 'report_texts' and x.status in ('queued', 'sent', 'unknown')
            and (x.created_at > now() - interval '1 day' or (x.purpose = 'report_again' and x.created_at > now() - interval '7 days'))) then act := 'again'; end if;
    elsif public.report_text_page_stopped(e164) then
      null;   -- stopped on their report: no text
    else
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
create or replace function public.report_text_first_ok(p_e164 text, p_day interval) returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.text_log g where g.to_norm = p_e164 and g.purpose in ('report_first', 'report_call', 'report_again') and g.status <> 'failed' and g.created_at > now() - p_day)
    and (select count(*) from public.text_log g where g.to_norm = p_e164 and g.purpose = 'report_first' and g.status <> 'failed' and g.created_at > now() - interval '30 days') < 3
$$;
create or replace function public.report_text_first(p_signup uuid, p_req uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; code text := public.report_text_code(); snd jsonb;
begin
  update public.report_signups set last_sent_at = now() where id = p_signup;
  update public.report_texts set status = 'waiting', asked_at = now() where id = p_req returning * into r;
  snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_confirm(r.suburbs, public.report_text_link(code)), 'report_first', code, null);
  update public.text_log set lands = r.suburb where id = (snd->>'log_id')::uuid;
  return snd || jsonb_build_object('purpose', 'report_first');
end $$;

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
    if not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false) then raise exception 'Their number is not checked'; end if;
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

create or replace function public.report_signup_reach(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_contact_methods m where m.contact_id = p_contact
    and ((m.kind = 'email' and m.value_norm = public.report_signup_email(s))
      or (s.way_in <> 'report' and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm)))
$$;
create or replace function public.report_call_open(s public.report_signups) returns boolean language sql stable security definer set search_path = public as $$
  select s.call_asked_at is not null and (
    exists (select 1 from public.crm_tasks t join public.leads l on l.id = t.lead_id where t.lead_id = s.lead_id and t.done_at is null and t.created_at <= s.call_asked_at and l.status = 'open' and l.became_file_at is null)
    or (s.call_asked_at > now() - interval '14 days'
      and not exists (select 1 from public.crm_tasks t where t.lead_id = s.lead_id and t.created_at <= s.call_asked_at and t.done_at >= s.call_asked_at)))
$$;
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
     and public.report_signup_reach(s, k.id) then   -- 078: the proven email, or the proven mobile when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id returning * into s;
  end if;
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null then   -- 078: the update is an email, so never without one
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
    if not public.report_call_open(s) then   -- 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
      callnew := true;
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
  update public.report_signups set more_at = now() where id = s.id returning * into s;
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s),   -- 078
      'consent', s.consent, 'wants', s.wants_update))
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', public.report_signup_email(s), 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update,
           'step', stepok, 'connected', l.connected_at is not null)) else '{}'::jsonb end;   -- (fourth review) so Tim's email says what happened
end $function$;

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
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id and l.id is not null
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and public.report_signup_reach(s, k.id) then   -- 078: or the proven mobile, when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id;
  end if;
  update public.report_signups set relab_pick = p_choice, relab_ticked_at = now() where id = s.id returning * into s;
  onlead := c.id is not null and l.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  if a is not null and s.address = '' and l.id is not null then
    if l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      note := pre || 'you ticked ' || a || ' as their home. It was not linked to them, because ' || case
        when not onlead then case when c.id is null then 'their record was joined or removed' else 'they are no longer one of the people on this lead' end
        when l.status <> 'open' then 'this lead is closed'
        when l.connected_at is not null then 'you have connected with them, so the lead is yours to shape'
        else 'this lead already has a place' end || '.';
    else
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
  elsif s.lead_id is null and s.dismissed_at is null then update public.report_signups set dismissed_at = now() where id = s.id;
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
    'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s), 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null, 'email', public.report_signup_email(s) is not null),   -- 071: a comma, not the end
    'texts', public.report_texts_shown(p_token, s));   -- 071: the card "Know the moment a home sells near you"
end $function$;

create or replace function public.report_public_report_kept(p_token text, p_net text, p_kept text) returns jsonb language plpgsql security definer set search_path = public as $$
declare j jsonb := public.report_public_report(p_token, p_net); s public.report_signups := public.report_by_token(p_token);
begin
  if j->>'ok' = 'true' and s.token_hash = public.report_token_hash(p_kept) then j := j || jsonb_build_object('mine', true, 'texts', public.report_texts_shown(p_kept, s)); end if;
  return j;
end $$;

create or replace function public.report_texts_page(s public.report_signups) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('texts', public.report_texts_state(s.id), 'suburbs', coalesce((select c.teaser->'suburbs' from public.report_cache c where c.id = 1), '{}'::jsonb), 'groups', public.report_groups(),
    'look', jsonb_build_object('contact', public.report_look()->'contact'),
    'more', jsonb_build_object('call', public.report_call_open(s), 'off', s.lead_id is null, 'email', public.report_signup_email(s) is not null))
$$;

create or replace function public.report_text_checked(p_log uuid, p_req uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare g public.text_log; r public.report_texts;
begin
  select * into g from public.text_log where id = p_log; select * into r from public.report_texts where id = p_req;
  perform 1 from public.report_signups where id = r.signup_id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || r.signup_id::text));
  select * into r from public.report_texts where id = p_req for update;
  if r.id is null or g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' then return false; end if;
  if r.status in ('waiting', 'unchecked') then update public.report_texts set status = 'checked', checked_at = coalesce(checked_at, now()) where id = r.id; end if;
  update public.text_log set opened_at = coalesce(opened_at, now()) where id = g.id;   -- (third review) the number proven by this text, kept for good
  return true;
end $$;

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
    update public.report_signups set dismissed_at = case when opened_at is not null and lead_id is null then coalesce(dismissed_at, now()) else dismissed_at end,
      opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  end if;
  return jsonb_build_object('ok', true, 'token', public.report_token(s.id), 'suburb', g.lands,   -- 077: the suburb the text was about, for the page to open on
    'view', vw, 'open', not wall, 'first_name', s.first_name, 'home', home, 'others', others, 'gone', g.purpose = 'report_sold' and home is null) || public.report_texts_page(s);
end $$;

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

create or replace function public.report_email_proven(p_id uuid, p_hash text) returns text language plpgsql security definer set search_path = public as $$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; x public.person_links; hops int; em text; nm text; other uuid; onm text; osame boolean; words text; ml text; note text;
  onlead boolean := false; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  for i in 1 .. 8 loop
    begin
      select * into s from public.report_signups where id = p_id for update nowait;
      if s.id is null or s.email_token_hash is distinct from p_hash then return 'closed'; end if;
      if s.email_proven_at is not null then return 'done'; end if;
      if s.email_asked_at < now() - interval '30 days' then return 'closed'; end if;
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
        if k.id is not null and k.archived_at is null and public.report_signup_reach(s, k.id) then c := k; end if;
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
create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text when a home sells in the suburbs you choose, with a link to see the home and its price.',   -- 078
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;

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
  if not keep_old then
    begin   -- 078: with no email, one sign-up a number: when another holds this number, this one keeps the number it had (the request has the new one)
      update public.report_signups set mobile = r.mobile, mobile_norm = mn where id = s.id;
    exception when unique_violation then null;
    end;
  end if;
  update public.report_texts set proven_at = now() where id = r.id;
  return true;
end $function$;

CREATE OR REPLACE FUNCTION public.text_log_result(p_id uuid, p_provider text, p_error text, p_unknown boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g public.text_log;
begin
  select * into g from public.text_log where id = p_id;
  if g.ref_kind = 'report_texts' and g.ref_id is not null then perform 1 from public.report_texts where id = g.ref_id for update; end if;
  g := null;
  update public.text_log set status = case when coalesce(p_unknown, false) then 'unknown' when p_error is null then 'sent' else 'failed' end, provider_id = left(p_provider, 100), error = left(p_error, 300),
    sent_at = case when p_error is null and not coalesce(p_unknown, false) then now() end
   where id = p_id and status = 'queued' returning * into g;
  if g.id is not null and g.ref_kind = 'report_texts' and g.purpose <> 'report_again' then
    if g.status in ('sent', 'unknown') then
      update public.report_texts set last_text_at = now(), seen_to = greatest(seen_to, coalesce(pending_to, seen_to)), pending_to = null where id = g.ref_id;
    else
      update public.report_texts set pending_to = null where id = g.ref_id;
      if g.purpose = 'report_call' then
        update public.report_texts set call_words = null, call_words_at = null where id = g.ref_id and kind = 'call' and mobile_e164 = g.to_norm;
      end if;
    end if;
  end if;
end $function$;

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
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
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
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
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

revoke all on function public.report_signup_guard(text, text, text, boolean), public.report_names_check(text, text), public.report_tag_clean(text), public.report_text_pick(jsonb, text[]),
  public.report_texts_limit(), public.report_texts_used(interval), public.report_text_cap(interval), public.report_texts_mark(text), public.report_text_already(text[], text),
  public.report_text_first(uuid, uuid), public.report_signup_reach(public.report_signups, uuid), public.report_signup_wall(public.report_signups),
  public.report_signup_email(public.report_signups), public.report_email_ok(text), public.report_email_token(uuid, text), public.report_texts_shown(text, public.report_signups),
  public.report_call_open(public.report_signups), public.report_text_first_ok(text, interval), public.report_text_page_stopped(text), public.report_text_stop_mark(text, timestamptz), public.report_text_last_stop(text, timestamptz), public.report_texts_page(public.report_signups), public.report_email_proven(uuid, text), public.report_text_checked(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell(), public.report_texts_refused(), public.report_public_text_email(text, text, text), public.report_public_report_kept(text, text, text) from public, anon, authenticated;
grant execute on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell(), public.report_texts_refused(), public.report_public_text_email(text, text, text), public.report_public_report_kept(text, text, text) to service_role;
revoke all on function public.agent_report_text_start(uuid, text) from public, anon;
grant execute on function public.agent_report_text_start(uuid, text) to authenticated;

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all(nineteen || helpers || doors || tims);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(nineteen) and p.oid::regprocedure::text <> 'report_text_cap(interval)';
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_after from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) into pol_after from pg_policies x;
  select md5(coalesce(string_agg((to_jsonb(x) - array['way_in', 'email_ask', 'email_token_hash', 'email_asked_at', 'email_proven_at'])::text, '|' order by x.id), '')) into signups_after from public.report_signups x;
  select md5(coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.report_texts x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.text_log x), '')
    || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.leads x), '') || coalesce((select string_agg(to_jsonb(x)::text, '|' order by x.id) from public.crm_contacts x), '')) into rows_after;
  out := out || 'no other function changed: ' || (others_before = others_after) || '; the same nineteen, with their owner, grants and security: ' || (meta_before = meta_after)
    || '; no trigger or policy changed: ' || (trg_before = trg_after and pol_before = pol_after) || '; every sign-up as it was, each marked as come by the report: ' || (signups_before = signups_after
      and not exists (select 1 from public.report_signups where way_in <> 'report')) || '; requests, texts, leads and people untouched: ' || (rows_before = rows_after) || '; ';
  out := out || 'the five for the door are the service role''s only, the one for Tim''s screen signed-in only, the helpers nobody''s: ' || (
    (select count(*) = 5 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any(doors))
    and has_function_privilege('authenticated', 'public.agent_report_text_start(uuid,text)', 'execute') and not has_function_privilege('anon', 'public.agent_report_text_start(uuid,text)', 'execute')
    and (select count(*) = cardinality(helpers) + 1 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname = any(helpers) or p.oid = 'public.report_text_cap(interval)'::regprocedure))) || '; ';
  ok := true;
  begin insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbnone', '029 9999 9899', '02999999899', 'online', repeat('b', 64)); ok := false; exception when check_violation then null; end;
  begin insert into public.report_signups (token_hash, first_name, last_name, via, way_in, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbnone', 'online', 'texts_page', repeat('b', 64)); ok := false; exception when check_violation then null; end;
  out := out || 'no email only by the new ways in, and only with a mobile: ' || ok || E';\n';

  -- ── room to work in: texting on, nothing counted against the day, three invented suburbs ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', today - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'), ('Rbhill', today - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', today - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_open('rb-su-net-0');
  out := out || 'the public page is told texts are on, and the card''s own words: ' || (j->'texts'->>'on' = 'true' and j->'texts'->'ask' = public.report_texts_ask()) || '; ';

  -- ── a new number ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbnew', 'mobile', '+64 29 999 99801', 'suburbs', jsonb_build_array('Rbvale', 'Rbhill', 'Rbvale'), 'stamp', good, 'tag', 'FaceBook', 'email', 'x@example.com', 'mainly', 'selling'), 'rb-su-net-1');
  select * into s from public.report_signups where mobile_norm = '02999999801' and email is null; select * into q from public.report_texts where signup_id = s.id;
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'a new number: kept with no email, its way in, tag and suburbs, waiting, with the consent words and time: ' || (s.email is null and s.way_in = 'texts_page' and s.via = 'online' and s.tag = 'facebook' and s.mainly is null
    and s.first_name = 'Rbtest' and s.mobile = '+64 29 999 99801' and s.mobile_norm = public.crm_norm_value('mobile', '029 999 99801') and s.last_sent_at = now() and q.status = 'waiting' and q.kind = 'sold' and q.suburbs = array['Rbvale', 'Rbhill'] and q.suburb = 'Rbvale'
    and q.mobile_e164 = '+642999999801' and q.consent_words = public.report_texts_ask()->>'words' and q.consent_at = now() and q.checked_at is null) || '; ';
  out := out || 'one text, 077''s confirmation word for word, its code kept only scrambled: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send'->>'to' = '+642999999801'
    and j->'send'->>'body' = 'You''re signed up for home sale texts in Rbvale and Rbhill. Tap to confirm: ' || link || code || tail
    and (select x.purpose = 'report_first' and x.status = 'queued' and x.lands = 'Rbvale' and x.ref_id = q.id and position(code in x.body) = 0 and x.code_hash = encode(extensions.digest(code, 'sha256'), 'hex') from public.text_log x where x.id = (j->'send'->>'log_id')::uuid)
    and not (j ? 'token') and not (j ? 'id')) || '; ';
  out := out || 'no person and no lead before the tap: ' || (s.contact_id is null and s.lead_id is null and s.opened_at is null and not exists (select 1 from public.crm_contacts x where x.display_name = 'Rbtest Rbnew')) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-1', null);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'it shows in Waiting to open with its way in: ' || coalesce((select e->>'way_in' = 'texts_page' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), false) || '; ';
  perform set_config('request.jwt.claims', '', true);

  -- what can't be taken: plain words, nothing kept
  ok := true;
  for r in select * from (values
      ('{"mobile": "03 477 0000"}'::jsonb, 'Please check your mobile number%'), ('{"mobile": "+61 412 000 000"}', 'Please check your mobile number%'), ('{"mobile": ""}', 'Please check your mobile number%'), ('{"mobile": "021 000"}', 'Please check your mobile number%'),
      ('{"first_name": "R"}', 'Please write your first and last name in full'), ('{"last_name": ""}', 'Please add your first and last name'), ('{"first_name": "www.example.com/1"}', 'Please check your name%'),
      ('{"suburbs": []}', 'Please choose a suburb from the list'), ('{"suburbs": ["Rbnowhere"]}', 'Please choose a suburb from the list'), ('{"suburbs": null}', 'Please choose a suburb from the list')) x(p, m) loop
    begin
      j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbad', 'mobile', '029 9999 9890', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good) || r.p, 'rb-su-net-2'); ok := false;
    exception when others then ok := ok and sqlerrm like r.m; end;
  end loop;
  out := out || 'a landline, an overseas number, one letter, a web address, no suburb: refused in plain words: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rbbad')) || '; ';
  ok := true;
  for r in select * from (values ('{"stamp": ""}'::jsonb, false), (jsonb_build_object('stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint)), false), ('{}', true)) x(p, sp) loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbbot', 'mobile', '029 9999 9891', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good) || r.p, 'rb-su-net-3', r.sp);
    ok := ok and j->>'ok' = 'true' and j->>'send' = 'false' and j->>'reason' = 'spam';
  end loop;
  out := out || 'a robot (no stamp, too quick, the hidden field): told nothing, nothing kept: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rbbot')) || '; ';
  update public.offer_settings set texts_on = false where id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rboff', 'mobile', '029 9999 9892', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-4');
  ok := j->>'ok' = 'false' and j->>'reason' = 'off' and public.report_public_open('rb-su-net-0')->'texts'->>'on' = 'false';
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now() - interval '3 hours' where id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rboff', 'mobile', '029 9999 9892', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-4');
  ok := ok and public.report_texts_held() and j->>'reason' = 'off';
  update public.offer_settings set texts_replies_clean_at = now() where id;
  out := out || 'texts off, or held: said so, nothing kept: ' || (ok and not exists (select 1 from public.report_signups where last_name = 'Rboff')) || E';\n';

  -- ── the same number again: the same answer, nothing changed, no second text ──
  select to_jsonb(x)::text into snap from public.report_signups x where x.id = s.id; select to_jsonb(x)::text into snap2 from public.report_texts x where x.id = q.id;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9801', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5');
  out := out || 'still waiting, asked again by anyone: the same answer, no text, nothing changed: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send' = 'null'::jsonb
    and (select to_jsonb(x)::text from public.report_signups x where x.id = s.id) = snap and (select to_jsonb(x)::text from public.report_texts x where x.id = q.id) = snap2
    and (select count(*) from public.report_signups where mobile_norm = '02999999801') = 1 and not exists (select 1 from public.report_signups where first_name = 'Other')) || '; ';
  ok := false; begin insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('a', 64), 'Rbtest', 'Rbtwice', '029 9999 9801', '02999999801', 'online', 'texts_page', repeat('b', 64)); exception when unique_violation then ok := true; end;
  out := out || 'the table itself allows one sign-up a mobile with no email: ' || ok || '; ';

  -- ── the tap ──
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, created_at) values ('person', 'Rbtest Rbnew', 'Rbtest Rbnew', 'lead', now() - interval '1 year') returning id into cid2;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm) values (cid2, 'mobile', '029 9999 9801', '02999999801');
  j := public.report_public_text_open(code, 'rb-su-net-1'); tk := j->>'token';
  ok := j->>'ok' = 'true' and j->>'suburb' = 'Rbvale' and j->>'view' = 'on' and j->>'open' = 'false' and j->>'gone' = 'false' and j->'home' = 'null'::jsonb and j->'others' = '[]'::jsonb and j->>'first_name' = 'Rbtest' and j->'texts'->>'state' = 'on' and not j ? 'rows';
  j := public.report_public_report(tk, 'rb-su-net-1');
  select * into s from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id; select * into c from public.crm_contacts where id = s.contact_id;
  out := out || 'the tap: number checked, texts on, "Your texts are on" and no report behind it: ' || (ok and j->>'ok' = 'true' and j->>'limited' = 'true' and j->>'first_name' = 'Rbtest' and not j ? 'rows' and j->'texts'->>'state' = 'on' and j->'texts'->'suburbs' = '["Rbvale", "Rbhill"]'::jsonb
    and j->'texts'->>'mobile' = '+64 29 999 99801') || ', with no market update to offer: ' || (j->'more'->>'email' = 'false') || '; ';
  out := out || 'the person and lead made now, its came from still found by every reader, in its own words: ' || (c.relationship = 'lead' and c.lead_source = 'sales_report' and c.marketing_consent = 'unknown' and l.kind = 'buyer' and l.status = 'open' and l.created_by = 'sales report'
    and l.came_from = 'Dunedin sales report, sale texts page (facebook)' and l.said like 'Signed up for home sale texts on % 20__, for Rbvale and Rbhill.') || '; ';
  out := out || 'the checked mobile on them, and no email row: ' || ((select count(*) = 1 and bool_and(m.kind = 'mobile' and m.value_norm = '02999999801') from public.crm_contact_methods m where m.contact_id = c.id)) || '; ';
  out := out || 'a NEW person though the same name and number are on record: asked as Same person, never joined: ' || (c.id <> cid2 and (select x.matched_by = 'new' and x.doubt_contact_id = cid2 and x.doubt like 'Same name and the same number as %' and x.resolved_at is null
    from public.person_links x where x.source = 'lead' and x.source_id = l.id and x.contact_id = c.id)) || '; ';
  out := replace(out, 'a NEW person', 'a new person');
  out := out || 'the first step to call them, tomorrow: ' || ((select count(*) from public.crm_tasks t where t.lead_id = l.id and t.source = 'report_trail:1' and t.title = 'Call Rbtest') = 1) || '; ';
  n := (select count(*) from public.leads where contact_id = c.id);
  j := public.report_public_report(tk, 'rb-su-net-1'); perform public.report_public_text_open(code, 'rb-su-net-1');
  out := out || 'opened again: still one person and one lead: ' || (n = 1 and (select count(*) from public.leads where contact_id = c.id) = 1 and (select contact_id = c.id and lead_id = l.id from public.report_signups where id = s.id)) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(l.id);
  out := out || 'the lead page: no email, its way in, the texts: ' || (j->0->>'email' is null and j->0->>'way_in' = 'texts_page' and j->0->'texts'->>'status' = 'checked') || E';\n';

  -- ── "Same person?" yes, then what they add still finds them, by the proven mobile ──
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = l.id), true);
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tk, 'rb-su-net-1', '{"consent": "true", "address": "19 Rbkept Street, Rbvale", "timing": "soon"}');
  select * into s from public.report_signups where id = s.id;
  out := out || 'after Same person, their address goes to the record kept, found by the mobile: ' || (s.contact_id = cid2 and exists (select 1 from public.crm_property_links x where x.contact_id = cid2 and x.role = 'owner' and x.source = 'lead' and x.is_current)) || '; ';
  out := out || 'a market update yes with no email is not taken: ' || (not s.consent and s.consent_at is null and j->'more'->>'consent' = 'false' and (select marketing_consent is distinct from 'opted_in' from public.crm_contacts where id = cid2)) || '; ';
  j := public.report_public_more(tk, 'rb-su-net-1', '{"call": "true"}');
  out := out || 'asked to call: Tim''s email has the mobile and no email: ' || (j->>'call_new' = 'true' and j->'person'->'email' = 'null'::jsonb and j->'person'->>'mobile' = '+64 29 999 99801') || '; ';

  -- 069's tick, after a join: the same rule (and never someone else on the lead)
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrelab', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good, 'panel', 'true', 'tag', 'bad tag!'), 'rb-su-net-6');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-2', null);
  perform public.report_public_report(public.report_public_text_open(code, 'rb-su-net-6')->>'token', 'rb-su-net-6');
  select * into s from public.report_signups where mobile_norm = '02999999802';
  out := out || 'the panel on the public report says so, a tag it can''t keep left out: ' || (s.way_in = 'texts_panel' and s.tag = '' and (select came_from = 'Dunedin sales report, sale texts panel' from public.leads where id = s.lead_id)) || '; ';
  insert into public.crm_contacts (kind, display_name, relationship) values ('person', 'Rbtest Rbkept', 'lead') returning id into cid;
  update public.person_links set doubt = 'Rb doubt', doubt_contact_id = cid where source = 'lead' and source_id = s.lead_id;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = s.lead_id), true);
  update public.report_signups set relab_state = 'found', relab_finds = '[{"address": "8 Rbtick Road", "suburb": "Rbvale"}]'::jsonb, relab_looked_at = now() where id = s.id;
  j := public.agent_report_relab_tick(s.id, 0);
  out := out || 'a home Tim ticks goes to the record kept too: ' || (j->>'linked' = 'true' and (select contact_id = cid from public.report_signups where id = s.id)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select * into s2 from public.report_signups where id = s.id;
  out := out || 'the record must hold what they proved: ' || (public.report_signup_reach(s2, cid) and not public.report_signup_reach(s2, cid2)) || E';\n';

  -- ── a number already on ──
  ok := true;
  for r in select x, y from generate_series(1, 6) x, unnest(array[5, 30, 60]) y loop
    ok := ok and length(public.report_text_already((select array_agg(repeat(chr(64 + z), r.y)) from generate_series(1, r.x) z), link || 'abcdefghijkl')) <= 306;
  end loop;
  out := out || 'its words within two parts (306) whatever they chose: ' || ok || '; ';
  update public.text_log set created_at = created_at - interval '2 days' where to_norm in ('+642999999801', '+642999999802');
  select * into q from public.report_texts where signup_id = s.id; update public.report_texts set last_text_at = now() - interval '2 days', seen_to = now() - interval '2 days', pending_to = now() - interval '1 minute' where id = q.id;
  select to_jsonb(x)::text into snap2 from public.report_texts x where x.id = q.id; select to_jsonb(x)::text into snap from public.report_signups x where x.id = s.id; n := (select count(*) from public.report_signups);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbdale', 'Rbhill'), 'stamp', good), 'rb-su-net-7');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'already on: the same answer, one text with their own suburbs and link: ' || (j->>'ok' = 'true' and j->>'later' = 'false'
    and j->'send'->>'body' = 'You''re already getting home sale texts in Rbvale. Change your suburbs here: ' || link || code || tail and (select purpose = 'report_again' from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-3', null);
  out := out || 'nothing of theirs changed, even once it is sent (their next sale text is not put off): ' || ((select to_jsonb(x)::text from public.report_texts x where x.id = q.id) = snap2 and (select to_jsonb(x)::text from public.report_signups x where x.id = s.id) = snap
    and (select count(*) from public.report_signups) = n) || '; ';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-7');
  out := out || 'a second time that day: the same answer, no text: ' || (j->>'ok' = 'true' and j->>'later' = 'false' and j->'send' = 'null'::jsonb) || '; ';
  out := out || 'that link opens their own texts: ' || (public.report_public_text_open(code, 'rb-su-net-6')->>'token' = public.report_token(s.id)) || '; ';
  -- on through the emailed report's own card: the same
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'email', 'rb-su-e@example.com', 'stamp', good), 'rb-su-net-8'); sid := (j->>'id')::uuid; tk := j->>'token';
  out := out || 'the emailed sign-up works as it did: ' || (j->>'send' = 'true' and j->>'email' = 'rb-su-e@example.com' and (select way_in = 'report' and email is not null from public.report_signups where id = sid)) || '; ';
  j := public.report_public_report(tk, 'rb-su-net-8'); ok := j->'more'->>'email' = 'true' and (select came_from = 'Dunedin sales report, online' and said like 'Asked for the Dunedin sales report on %' from public.leads where id = (select lead_id from public.report_signups where id = sid));
  j := public.report_public_texts(tk, 'rb-su-net-8', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9803"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-4', null);
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-9');
  ok := ok and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null);
  perform public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-8'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999803';
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-9');
  code := substring(j2->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'a number waiting or on through the emailed report: that report''s own link, no second sign-up: ' || (ok and j2->'send'->>'body' like 'You''re already getting home sale texts in Rbhill.%' and public.report_public_text_open(code, 'rb-su-net-8')->>'token' = tk
    and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null)) || E';\n';

  -- ── stopped ──
  perform public.text_stop_number('+642999999802', 'reply', 'Replied: STOP');
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999802' and status <> 'note'; n := (select count(*) from public.text_log);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrelab', 'mobile', '029 9999 9802', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-10');
  perform public.text_stop_number('+642999999810', 'reply', 'Replied: STOP');   -- one that stopped and has no sign-up left
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbgone', 'mobile', '029 9999 9810', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-10');
  out := out || 'stopped by a reply, with a sign-up or without: the same answer, no text, nothing kept: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and j2 = j and not exists (select 1 from public.report_signups where mobile_norm = '02999999810')
    and (select count(*) from public.text_log where status <> 'note') = n - (select count(*) from public.text_log where status = 'note') + 1 and (select status = 'stopped' from public.report_texts where signup_id = s.id)) || '; ';
  perform public.report_public_texts(tk, 'rb-su-net-8', '{"stop": "true"}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999803';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbemail', 'mobile', '029 9999 9803', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-11');
  out := out || 'stopped on their report: the same: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and not exists (select 1 from public.report_signups where mobile_norm = '02999999803' and email is null)) || '; ';

  -- ── a first text that failed ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfailed', 'mobile', '029 9999 9804', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-12');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'MessageMedia said 500'); select * into s from public.report_signups where mobile_norm = '02999999804';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9804', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-12');
  select * into s2 from public.report_signups where mobile_norm = '02999999804';
  out := out || 'its first text failed: asked again it goes, on the same sign-up with what was first given: ' || (s2.id = s.id and s2.first_name = 'Rbtest' and j->'send'->>'body' like 'You''re signed up for home sale texts in Rbvale. Tap%') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-5', null);

  -- ── cleared after 30 days, never tapped ──
  update public.report_signups set created_at = now() - interval '40 days', last_sent_at = now() - interval '29 days' where id = s.id; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  ok := exists (select 1 from public.report_signups where id = s.id);
  update public.report_signups set last_sent_at = now() - interval '31 days' where id = s.id; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  out := out || 'never tapped: cleared 30 days after its text, not before: ' || (ok and not exists (select 1 from public.report_signups where id = s.id) and not exists (select 1 from public.report_texts where mobile_e164 = '+642999999804')) || '; ';

  -- ── a checked number changed to one another sign-up holds ──
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmove', 'mobile', '029 9999 9805', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-13');
  tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-13')->>'token'; perform public.report_public_report(tk, 'rb-su-net-13');
  update public.report_texts set mobile = '029 9999 9801', mobile_e164 = '+642999999801', checked_at = now(), proven_at = null where signup_id = (select id from public.report_signups where mobile_norm = '02999999805');
  select id into sid from public.report_signups where mobile_norm = '02999999805';
  ok := false; begin ok := public.report_text_proven((select id from public.report_texts where signup_id = sid)); exception when others then ok := false; end;
  out := out || 'a number moved to one another such sign-up holds: no error, both keep their own: ' || (ok and (select mobile_norm = '02999999805' from public.report_signups where id = sid) and (select count(*) = 1 from public.report_signups where mobile_norm = '02999999801' and email is null)) || E';\n';

  -- ── the day's 200 ──
  update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days'; delete from public.offer_hits where kind like 'report%';
  out := out || 'the limit is 200, in one place: ' || (public.report_texts_limit() = 200 and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'report_text_cap|text_log' and p.prosrc ~ '< 50\y')) || '; ';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 159);
  j := public.report_texts_tell(); insert into public.text_log (to_norm, body, purpose, status) values ('+642999999000', 'rb', 'rb_test', 'queued');
  j2 := public.report_texts_tell();
  out := out || '159: nothing to tell; 160: Tim told once, with the right numbers: ' || (j->>'tell_tim' = 'false' and j2->>'tell_tim' = 'true' and j2->>'tell' = 'warn' and j2->>'limit' = '200' and j2->>'used' = '160' and j2 ? 'tim_email' and public.report_texts_tell()->>'tell_tim' = 'false') || '; ';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 39);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rblast', 'mobile', '029 9999 9806', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-14');
  j2 := public.report_texts_tell();
  out := out || 'the 200th goes, and then Tim is told once: ' || (j->>'later' = 'false' and j->'send'->>'log_id' is not null and j2->>'tell_tim' = 'true' and j2->>'tell' = 'cap' and j2->>'used' = '200' and public.report_texts_tell()->>'tell_tim' = 'false') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-6', null);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbowed', 'mobile', '029 9999 9807', 'suburbs', jsonb_build_array('Rbhill'), 'stamp', good), 'rb-su-net-15');
  select * into s from public.report_signups where mobile_norm = '02999999807'; select * into q from public.report_texts where signup_id = s.id;
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbgone', 'mobile', '029 9999 9810', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-15');
  out := out || 'the 201st: kept, not texted, told it comes in the morning; a stopped number and one waiting are told the same: ' || (j->>'ok' = 'true' and j->>'later' = 'true' and j->'send' = 'null'::jsonb and j->>'tell_tim' = 'false' and s.id is not null and s.last_sent_at is null and q.status = 'waiting'
    and j2 = j and public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rblast', 'mobile', '029 9999 9806', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-15') = j) || '; ';
  delete from public.offer_hits where kind = 'report_text_cap';
  out := out || 'when no text was sent after the 200th, the first refusal tells Tim instead, once: ' || (public.report_text_cap()->>'tell_tim' = 'true' and public.report_text_cap()->>'tell_tim' = 'false') || '; ';
  -- the next morning: yesterday's run a few seconds under 24 hours ago, the rest later than that; one owed for 9 days while texts were held
  update public.text_log set created_at = now() - interval '23 hours 59 minutes' where created_at > now() - interval '1 day' and purpose = 'rb_test';
  update public.report_signups set created_at = now() - interval '9 days' where id = s.id; update public.report_texts set asked_at = now() - interval '9 days', status = 'unchecked' where id = q.id;
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 64), 'Rbtest', 'Rbthree', '029 9999 9808', '02999999808', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9808', '+642999999808', 'waiting', 'Rb words', now()) returning * into q2;
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, error, created_at) select '+642999999808', 'rb', 'report_first', 'report_texts', q2.id, 'failed', 'Rb failure', now() - interval '3 days' from generate_series(1, 3);
  -- someone on, with a sale waiting: they come after
  update public.report_texts set suburb = 'Rbvale', suburbs = array['Rbvale'], status = 'checked', checked_at = now() - interval '3 days', proven_at = now(), stopped_at = null, stop_how = null, seen_to = now() - interval '5 hours', last_text_at = now() - interval '3 days', pending_to = null
   where signup_id = (select id from public.report_signups where mobile_norm = '02999999805' and email is null);
  j := public.report_texts_run();
  select * into s2 from public.report_signups where id = s.id; select * into q from public.report_texts where id = q.id;
  out := out || 'the next morning''s run: the one owed goes first, before the day''s sale texts, marked as a first text: ' || (j->'texts'->0->>'to' = '+642999999807' and j->'texts'->0->>'purpose' = 'report_first' and j->'texts'->0->>'body' like 'You''re signed up for home sale texts in Rbhill. Tap to confirm: %'
    and exists (select 1 from jsonb_array_elements(j->'texts') with ordinality x(e, o) where e->>'to' = '+642999999801' and e->>'body' like '% just sold in Rbvale%' or e->>'body' like 'Just sold in Rbvale%' and not e ? 'purpose')) || '; ';
  out := out || 'its clocks start then (7 days, 30 days): ' || (s2.last_sent_at = now() and q.asked_at = now() and q.status = 'waiting') || '; one that failed three times is not tried again: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999808')) || '; ';
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, null, 'Not sent: the day''s run ran out of time, so the next run sends it');
  j := public.report_texts_run();
  out := out || 'one the run had no time for goes with the next: ' || (j->'texts'->0->>'to' = '+642999999807') || '; ';
  -- the first texts use up the last of the day's: no sale text then, and Tim is told
  perform public.text_log_result((j->'texts'->0->>'log_id')::uuid, null, 'Not sent: rb'); update public.report_texts set seen_to = now() - interval '5 hours', last_text_at = null, pending_to = null where mobile_e164 = '+642999999801' and status = 'checked';
  delete from public.text_log where purpose = 'report_sold' and to_norm like '+6429999998%'; delete from public.offer_hits where kind like 'report_text_%';
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_test', 'queued' from generate_series(1, 199 - public.report_texts_used(interval '23 hours 30 minutes'));
  j := public.report_texts_run();
  out := out || 'with one left it goes to the one owed, the sale texts wait, and Tim is told: ' || (jsonb_array_length(j->'texts') = 1 and j->'texts'->0->>'to' = '+642999999807' and j->>'tell_tim' = 'true' and j->>'limit' = '200') || '; ';
  j := public.report_texts_run();
  out := out || 'none left: nothing goes: ' || (j->'texts' = '[]'::jsonb and j->>'tell_tim' = 'false') || E';\n';

  -- ═══ second part: one home a link, and the wall ═══
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  insert into public.market_sales (suburb, sold_on, price, source, address, bedrooms, days_to_sell, photos, created_at) values ('Rbvale', today - 1, 731731, 'other', '12 Rbwall Street', 3, 24, '[{"path": "sales/rb/w1.jpg", "position": 1}]', now() - interval '1 hour') returning id into h1;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, photos, created_at) values ('Rbvale', today - 2, 812812, 'other', '3 Rbwall Road', 11, '[{"path": "sales/rb/w2.jpg", "position": 1}]', now() - interval '1 hour') returning id into h2;
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, photos, created_at) values ('Rbvale', today - 3, 913913, 'other', '9 Rbwall Lane', 12, '[{"path": "sales/rb/w3.jpg", "position": 1}]', now() - interval '1 hour') returning id into h3;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbwall', 'mobile', '029 9999 9840', 'suburbs', jsonb_build_array('Rbvale', 'Rbhill'), 'stamp', good), 'rb-su-net-40');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-w1', null);
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-40'); tk := j2->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999840'; select * into q from public.report_texts where signup_id = s.id;
  out := out || 'the first text''s link: "Your texts are on", the person and lead made by the tap itself: ' || (j2->>'view' = 'on' and j2->>'gone' = 'false' and s.lead_id is not null and s.contact_id is not null and s.opened_at is not null and s.open_count = 1
    and j2->'suburbs'->>'Rbvale' = '4' and j2->'look' ? 'contact' and not j2->'look' ? 'review' and j2->'more'->>'off' = 'false') || '; ';
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '2 days' where id = q.id;
  j := public.report_texts_run(); select e into j2 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999840';
  code := substring(j2->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-w2', null);
  out := out || 'the day''s text for several: the first named, and no price: ' || (j2->>'body' = '3 homes just sold in Rbvale: 12 Rbwall Street; 3 Rbwall Road and 1 more. See the first one and its price: ' || link || code || tail and j2->>'body' !~ '731|812|913|\$') || '; ';
  -- asked directly, with the link their phone keeps
  j := public.report_public_report(tk, 'rb-su-net-40');
  out := out || 'the report asked for directly: no rows, no price, no address: ' || (j->>'ok' = 'true' and j->>'limited' = 'true' and not j ? 'rows' and not j ? 'consent_ask' and j::text !~ '731731|812812|913913|Rbwall (Street|Road|Lane)|sales/rb') || '; ';
  j := public.report_public_photos(tk, 'rb-su-net-40', array[h1, h2, h3, (select id from public.market_sales where address = '21 Rbexample Street')], 'rbvale');
  out := out || 'photos asked for directly: only that text''s first home: ' || (j->'photos' = jsonb_build_object(h1, jsonb_build_array('sales/rb/w1.jpg'))) || '; ';
  j := public.report_public_text_open(code, 'rb-su-net-40');
  out := out || 'the link: one home with its price, the others by address and suburb only: ' || (j->>'view' = 'home' and j->'home'->>0 = h1::text and j->'home'->>1 = '12 Rbwall Street' and j->'home'->>2 = 'Rbvale' and j->'home'->>4 = '731731' and j->'home'->>9 = '1'
    and j->'others' = '[{"address": "3 Rbwall Road", "suburb": "Rbvale"}, {"address": "9 Rbwall Lane", "suburb": "Rbvale"}]'::jsonb and j->>'open' = 'false' and j::text !~ '812812|913913' and position(h2::text in j::text) = 0 and position(h3::text in j::text) = 0 and not j ? 'rows') || '; ';
  out := out || 'opened again, the same home: ' || (public.report_public_text_open(code, 'rb-su-net-40')->'home' = j->'home') || '; ';
  -- another number's text shows them nothing of its home
  update public.text_log set sale_ids = array[h2, h1] where id = (select x.id from public.text_log x where x.to_norm = '+642999999801' and x.ref_kind = 'report_texts' order by x.created_at desc limit 1);
  out := out || 'a home in someone else''s text: no photo: ' || (public.report_public_photos(tk, 'rb-su-net-40', array[h2], '')->'photos' = '{}'::jsonb) || '; ';
  update public.text_log set created_at = now() - interval '31 days' where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  out := out || 'after the text''s 30 days: the link closed and its photo too: ' || (public.report_public_text_open(code, 'rb-su-net-40')->>'reason' = 'closed' and public.report_public_photos(tk, 'rb-su-net-40', array[h1], '')->'photos' = '{}'::jsonb) || '; ';
  update public.text_log set created_at = now() where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  update public.market_sales set left_out = true where id = h1; delete from public.report_cache where id = 1;
  j := public.report_public_text_open(code, 'rb-su-net-40'); update public.market_sales set left_out = false where id = h1; delete from public.report_cache where id = 1;
  update public.text_log set sale_ids = null where code_hash = encode(extensions.digest(code, 'sha256'), 'hex'); j2 := public.report_public_text_open(code, 'rb-su-net-40');
  update public.text_log set sale_ids = array[h1, h2, h3] where code_hash = encode(extensions.digest(code, 'sha256'), 'hex');
  out := out || 'the home left out since, or an older text with none kept: "Your texts are on", said kindly: ' || (j->>'ok' = 'true' and j->>'view' = 'on' and j->>'gone' = 'true' and j->'home' = 'null'::jsonb and j->'others' = '[]'::jsonb and j2->>'view' = 'on' and j2->>'gone' = 'true') || '; ';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbhill', today - 1, 654654, 'other', '5 Rbwall Place', 12, now() - interval '30 minutes');
  update public.report_texts set seen_to = now() - interval '40 minutes', last_text_at = now() - interval '2 days' where id = q.id; update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999840';
  delete from public.report_cache where id = 1; j := public.report_texts_run(); select e into j2 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999840';
  out := out || 'one home: ' || (j2->>'body' = 'Just sold in Rbhill: 5 Rbwall Place. See the home and its price: ' || link || substring(j2->>'body' from '\?s=([A-Za-z0-9_-]{12}) ') || tail
    and (select lands = 'Rbhill' from public.text_log where id = (j2->>'log_id')::uuid)) || '; ';
  perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-w3', null);
  -- a mobile typed behind the wall is not looked at
  n := (select count(*) from public.text_log);
  j := public.report_public_texts(tk, 'rb-su-net-40', '{"call": "true", "mobile": "029 9999 9898"}'); j2 := public.report_public_texts(tk, 'rb-su-net-40', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9898"}');
  out := out || 'behind the wall a mobile typed is not looked at, and nothing is texted: ' || (j->>'mobile' = '029 9999 9840' and j->>'checked' = 'true' and not j ? 'hidden' and j2->>'ok' = 'true' and j2->'texts'->'suburbs' = '["Rbvale"]'::jsonb and j2->'texts'->>'mobile' = '029 9999 9840' and j2->'texts'->>'state' = 'on'
    and n = (select count(*) from public.text_log) and not exists (select 1 from public.report_texts where signup_id = s.id and kind = 'call')) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-40', '{"stop": "true"}'); j2 := public.report_public_texts(tk, 'rb-su-net-40', '{"suburbs": ["Rbvale", "Rbhill"]}');
  out := out || 'stop, and on again at once: ' || (j->'texts'->>'state' = 'stopped' and j2->'texts'->>'state' = 'on' and j2->'send' = 'null'::jsonb) || E';\n';

  -- ── the email ──
  ok := true;
  foreach v in array array['', 'nope', 'a@b', 'a@example.com;b@example.com', 'a@example.com,b@example.com', 'a b@example.com', repeat('a', 250) || '@example.com'] loop
    begin perform public.report_public_text_email(tk, 'rb-su-net-40', v); ok := false; exception when others then ok := ok and sqlerrm = 'Please check your email address'; end;
  end loop;
  out := out || 'an email that isn''t one is refused in plain words, and a link that isn''t theirs is closed: ' || (ok and public.report_public_text_email(repeat('A', 43), 'rb-su-net-40', 'rb-su-x@example.com')->>'reason' = 'closed'
    and public.report_public_text_email(null, 'rb-su-net-40', 'rb-su-x@example.com')->>'reason' = 'closed') || '; ';
  j := public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-wrong@example.com'); tk2 := j->>'token';
  j2 := public.report_public_text_email(tk, 'rb-su-net-40', ' RB-su-Right@Example.com '); tk3 := j2->>'token';
  select * into s from public.report_signups where id = s.id;
  out := out || 'asked for: nothing is theirs yet, each email''s link its own, never the phone''s: ' || (j->>'send' = 'true' and j2->>'email' = 'rb-su-right@example.com' and j2->>'first_name' = 'Rbtest' and j2 ? 'contact' and tk2 ~ '^[A-Za-z0-9_-]{43}$' and tk3 ~ '^[A-Za-z0-9_-]{43}$' and tk2 <> tk3 and tk3 <> tk
    and s.email is null and s.email_ask = 'rb-su-right@example.com' and s.email_proven_at is null and s.email_token_hash = public.report_token_hash(tk3)
    and not exists (select 1 from public.crm_contact_methods where value_norm in ('rb-su-right@example.com', 'rb-su-wrong@example.com'))
    and public.report_public_report(tk, 'rb-su-net-40')->>'limited' = 'true') || '; ';
  perform set_config('request.jwt.claims', agent, true); j := public.agent_report_signups(s.lead_id); perform set_config('request.jwt.claims', '', true);
  out := out || 'Tim''s lead page: asked for by email, not opened, the email not shown yet: ' || (j->0->>'email' is null and j->0->>'email_asked_at' is not null and j::text !~ 'rb-su-') || '; ';
  out := out || 'before it is opened its link does nothing else, and the first email''s is closed: ' || (public.report_public_report(tk2, 'rb-su-net-41')->>'reason' = 'closed' and public.report_public_photos(tk3, 'rb-su-net-41', array[h1], '')->>'reason' = 'closed'
    and public.report_public_more(tk3, 'rb-su-net-41', '{"call": "true"}')->>'reason' = 'closed' and public.report_public_texts(tk3, 'rb-su-net-41', '{"stop": "true"}')->>'reason' = 'closed' and public.report_public_text_email(tk3, 'rb-su-net-41', 'rb-su-x@example.com')->>'reason' = 'closed') || '; ';
  perform public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-right@example.com');   -- the third that day
  j := public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-right@example.com');
  out := out || 'the same email again is the same link; a fourth ask that day from one sign-up is said plainly: ' || ((select email_token_hash = public.report_token_hash(tk3) from public.report_signups where id = s.id) and j->>'ok' = 'false' and j->>'reason' = 'too_many_emails') || '; ';
  select count(*) into n from public.crm_tasks where lead_id = s.lead_id;
  j := public.report_public_report(tk3, 'rb-su-net-41');
  select * into s2 from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id;
  out := out || 'opened: the report, every home: ' || (j->>'ok' = 'true' and not j ? 'limited' and exists (select 1 from jsonb_array_elements(j->'rows') e where e->>0 = h2::text and e->>4 = '812812')
    and j->'more'->>'email' = 'true' and j->'texts'->>'state' = 'on') || '; ';
  out := out || 'on the same sign-up, person and lead, texts still on, no second of anything, no step added: ' || (s2.email = 'rb-su-right@example.com' and s2.email_proven_at is not null and s2.contact_id = s.contact_id and s2.lead_id = s.lead_id and s2.way_in = 'texts_page'
    and (select count(*) = 1 and bool_and(m.got = 'given') from public.crm_contact_methods m where m.contact_id = s.contact_id and m.kind = 'email' and m.value_norm = 'rb-su-right@example.com')
    and (select count(*) from public.leads where contact_id = s.contact_id) = 1 and n = (select count(*) from public.crm_tasks where lead_id = s.lead_id) and l.said like '%: Asked for the full report by email and opened it: rb-su-right@example.com.'
    and exists (select 1 from public.report_texts where signup_id = s.id and status = 'checked') and not exists (select 1 from public.person_links where source = 'lead' and source_id = l.id and doubt is not null)) || '; ';
  out := out || 'the emailed link is never told their mobile, the phone''s own is: ' || (j->'texts'->'mobile' = 'null'::jsonb and j->'texts'->'call_mobile' = 'null'::jsonb and j->'texts'->>'hidden' = 'true' and j::text !~ '9999 ?9840' and public.report_public_report(tk, 'rb-su-net-40')->'texts'->>'mobile' = '029 9999 9840'
    and public.report_public_texts(tk3, 'rb-su-net-41', '{"call": "true"}')->>'hidden' = 'true' and public.report_public_texts(tk3, 'rb-su-net-41', '{"suburbs": ["Rbvale", "Rbhill"]}')::text !~ '9840') || '; ';
  out := out || 'the phone''s link opens the report now too; asked for again there is nothing to send: ' || (jsonb_typeof(public.report_public_report(tk, 'rb-su-net-40')->'rows') = 'array' and public.report_public_text_email(tk, 'rb-su-net-40', 'rb-su-x@example.com') = '{"ok": true, "open": true, "send": false}'::jsonb) || '; ';
  j := public.report_public_text_open(code, 'rb-su-net-40');
  out := out || 'a sale text''s link still opens its one home, told the report is open: ' || (j->>'view' = 'home' and j->>'open' = 'true' and j->>'suburb' = 'Rbvale' and jsonb_array_length(j->'others') = 2 and not j ? 'rows') || '; ';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Someone', 'last_name', 'Else', 'email', 'rb-su-right@example.com', 'stamp', good), 'rb-su-net-42');
  out := out || 'the public form with that email: the same sign-up, its email''s link, never the phone''s: ' || (j->>'send' = 'true' and (j->>'id')::uuid = s.id and j->>'token' = tk3 and (select first_name = 'Rbtest' from public.report_signups where id = s.id)) || '; ';
  j := public.report_public_more(tk3, 'rb-su-net-41', '{"consent": "true", "call": "true"}');
  out := out || 'the market update can be said yes to now, and Tim''s email about a call has both: ' || (j->'more'->>'consent' = 'true' and (select marketing_consent = 'opted_in' from public.crm_contacts where id = s.contact_id) and j->'person'->>'email' = 'rb-su-right@example.com' and j->'person'->>'mobile' = '029 9999 9840' and j->'person'->>'way_in' = 'texts_page') || E';\n';

  -- ── an email that is someone else's already ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbholder', 'email', 'rb-su-taken@example.com', 'stamp', good), 'rb-su-net-43'); sid := (j->>'id')::uuid;
  perform public.report_public_report(j->>'token', 'rb-su-net-43'); select contact_id into cid2 from public.report_signups where id = sid;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbvisit', 'mobile', '029 9999 9841', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-44');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-v1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-44')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999841'; cid := s.contact_id;
  select to_jsonb(x)::text into snap from public.report_signups x where x.id = sid; select to_jsonb(x)::text into snap2 from public.crm_contacts x where x.id = cid2;
  j := public.report_public_text_email(tk, 'rb-su-net-44', 'rb-su-taken@example.com'); tk3 := j->>'token';
  out := out || 'asked for: the same answer as any email: ' || ((select array_agg(k order by k) from jsonb_object_keys(j) k) = array['contact', 'email', 'first_name', 'id', 'ok', 'send', 'token'] and j->>'first_name' = 'Rbtest' and (j->>'id')::uuid = s.id) || '; ';
  j := public.report_public_report(tk3, 'rb-su-net-45'); select * into s from public.report_signups where id = s.id;
  out := out || 'opened: they get their report, nothing of the other''s is shown or changed, and nothing joins: ' || (jsonb_typeof(j->'rows') = 'array' and j->'texts'->'suburbs' = '["Rbvale"]'::jsonb and j->'more'->>'email' = 'true' and j::text !~ 'Rbholder' and s.email is null and s.email_proven_at is not null and s.contact_id = cid
    and (select to_jsonb(x)::text from public.report_signups x where x.id = sid) = snap and (select to_jsonb(x)::text from public.crm_contacts x where x.id = cid2) = snap2 and (select count(*) = 2 from public.crm_contact_methods where value_norm = 'rb-su-taken@example.com')) || '; ';
  select * into pl2 from public.person_links where source = 'lead' and source_id = s.lead_id;
  out := out || 'Tim is asked "Same person?": ' || (pl2.contact_id = cid and pl2.doubt_contact_id = cid2 and pl2.doubt = 'Same email as Rbtest Rbholder, already on record with a different name. Check whether they are the same person.') || '; ';
  perform set_config('request.jwt.claims', agent, true); perform public.agent_person_link_resolve(pl2.id, true); j := public.agent_report_signups(s.lead_id); perform set_config('request.jwt.claims', '', true);
  j2 := public.report_public_more(tk3, 'rb-su-net-45', '{"consent": "true"}');
  out := out || 'he says yes: what they add goes to the record kept, and his page has the email: ' || (j2->'more'->>'consent' = 'true' and (select contact_id = cid2 from public.report_signups where id = s.id) and (select marketing_consent = 'opted_in' from public.crm_contacts where id = cid2)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = s.id::text and e->>'email' = 'rb-su-taken@example.com' and e->>'email_asked_at' is null)) || '; ';
  -- a question about someone else is already waiting; the same email a third time
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbthird', 'mobile', '029 9999 9842', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-46');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-t1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-46')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999842';
  update public.person_links set doubt = 'Rb waiting', doubt_contact_id = (select contact_id from public.report_signups where mobile_norm = '02999999840') where source = 'lead' and source_id = s.lead_id;
  perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-46', 'rb-su-taken@example.com')->>'token', 'rb-su-net-46');
  out := out || 'a question already waiting about someone else is left, and this one goes in the lead''s notes: ' || ((select doubt = 'Rb waiting' from public.person_links where source = 'lead' and source_id = s.lead_id)
    and (select notes like 'Sales report, %: gave the email rb-su-taken@example.com. Same email as Rbtest Rbholder, already on record with a different name. Check whether%' from public.leads where id = s.lead_id)) || '; ';
  -- the address's own limit, silent; its link's 30 days; a person taken off the lead
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfourth', 'mobile', '029 9999 9843', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-47');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-f1', null); tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-47')->>'token';
  select * into s from public.report_signups where mobile_norm = '02999999843';
  j := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-taken@example.com');
  out := out || 'a fourth email in a day to one address, whoever asks: nothing sent, nothing said, nothing kept: ' || (j->>'ok' = 'true' and j->>'send' = 'false' and not j ? 'token' and (select email_ask is null from public.report_signups where id = s.id)) || '; ';
  tk3 := public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token'; update public.report_signups set email_asked_at = now() - interval '31 days' where id = s.id;
  ok := public.report_public_report(tk3, 'rb-su-net-47')->>'reason' = 'closed'; perform public.report_signup_guard(repeat('d', 64), null, good, false);
  out := out || 'never opened: closed after 30 days and the email let go, the texts not: ' || (ok and (select email_ask is null and email_token_hash is null and email_asked_at is null from public.report_signups where id = s.id) and exists (select 1 from public.report_texts where signup_id = s.id and status = 'checked')) || '; ';
  delete from public.lead_people where lead_id = s.lead_id; perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-47', 'rb-su-late@example.com')->>'token', 'rb-su-net-47');
  out := out || 'taken off the lead by Tim: their report opens, and no one is given the email: ' || (not public.report_signup_wall((select x from public.report_signups x where x.id = s.id)) and not exists (select 1 from public.crm_contact_methods where value_norm = 'rb-su-late@example.com')
    and (select notes like '%opened the full report from the email rb-su-late@example.com, but they are no longer one of the people on this lead%' from public.leads where id = s.lead_id)) || '; ';
  ok := true;
  begin update public.report_signups set email_proven_at = now(), email_ask = null, email_token_hash = null, email_asked_at = null where id = s.id; ok := false; exception when check_violation then null; end;
  begin update public.report_signups set email_ask = 'Not An Email' where id = s.id; ok := false; exception when check_violation then null; end;
  out := out || 'the table keeps the pair together and the email''s shape: ' || ok || E';\n';

  -- ═══ after the independent review ═══
  -- ── still waiting: one more first text, a day apart, 3 in 30 days, with what was first given ──
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbagain', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-50');
  code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r1', null);
  select * into s from public.report_signups where mobile_norm = '02999999850'; ok := true; n := 0; v := '';
  for i in 1 .. 4 loop
    -- 23 hours after the last: nothing; 25 hours after: one more, until three have gone in 30 days
    update public.text_log set created_at = created_at - interval '23 hours' where to_norm = '+642999999850';
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5' || i);
    ok := ok and j = '{"ok": true, "later": false, "send": null}'::jsonb;
    update public.text_log set created_at = created_at - interval '2 hours' where to_norm = '+642999999850'; update public.report_texts set status = 'unchecked', asked_at = now() - interval '8 days' where signup_id = s.id;
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-5' || i);
    ok := ok and j->>'ok' = 'true' and j->>'later' = 'false' and (select array_agg(k order by k) from jsonb_object_keys(j) k) = array['later', 'ok', 'send'];
    if j->'send'->>'log_id' is not null then
      n := n + 1; v := v || i; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r' || i, null);
      ok := ok and j->'send'->>'body' like 'You''re signed up for home sale texts in Rbvale. Tap to confirm: %' and j->'send'->>'purpose' = 'report_first' and (select x.status = 'waiting' and x.asked_at = now() from public.report_texts x where x.signup_id = s.id);
    end if;
  end loop;
  out := out || 'still waiting, asked for again: one more a day after the last, three in 30 days and no fourth, the same answer: ' || (ok and n = 2 and v = '12') || '; ';
  update public.text_log set created_at = created_at - interval '26 days' where id = (select x.id from public.text_log x where x.to_norm = '+642999999850' order by x.created_at limit 1);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-55');
  select * into s2 from public.report_signups where mobile_norm = '02999999850'; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-r9', null);
  out := out || 'the first 30 days old: one more; the name and suburbs first given kept throughout, one sign-up: ' || (j->'send'->>'log_id' is not null and s2.id = s.id and s2.first_name = 'Rbtest' and s2.last_sent_at = now() and (select suburbs = array['Rbvale'] from public.report_texts where signup_id = s.id)
    and not exists (select 1 from public.report_signups where first_name = 'Other')) || '; ';
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-55');
  out := out || 'the newest link opens it: ' || (j2->>'ok' = 'true' and j2->'texts'->>'state' = 'on') || '; ';
  -- waiting, then STOP; and the day's 200 used
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbhalt', 'mobile', '029 9999 9851', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-56'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-h1', null);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-56'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-h2', null);
  update public.text_log set created_at = created_at - interval '25 hours' where to_norm in ('+642999999851', '+642999999852'); perform public.text_stop_number('+642999999851', 'reply', 'Replied: STOP');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbhalt', 'mobile', '029 9999 9851', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-57');
  insert into public.text_log (to_norm, body, purpose, status) select '+642999999000', 'rb', 'rb_spare', 'queued' from generate_series(1, 200);
  j2 := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-57');
  delete from public.text_log where purpose = 'rb_spare'; delete from public.offer_hits where kind like 'report%';
  out := out || 'not to a number that stopped, nor past the day''s 200: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and j2->'send' = 'null'::jsonb and j2->>'later' = 'true') || '; ';
  -- already on: at most once in 7 days
  update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999850'; n := 0;
  for i in 1 .. 4 loop
    j := public.report_public_text_signup(jsonb_build_object('first_name', 'Other', 'last_name', 'Person', 'mobile', '029 9999 9850', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-58');
    if j->'send'->>'log_id' is not null then n := n * 10 + i; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-a' || i, null); end if;
    update public.text_log set created_at = created_at - case i when 3 then interval '4 days 1 hour' else interval '36 hours' end where to_norm = '+642999999850';
  end loop;
  out := out || 'already on: that text once in 7 days, not daily: ' || (n = 14) || '; ';

  -- ── the morning's run: a number stopped or on through another sign-up is never sent a first text ──
  delete from public.offer_hits where kind like 'report%';
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 63) || '1', 'Rbtest', 'Rbtwo', '029 9999 9853', '02999999853', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9853', '+642999999853', 'waiting', 'Rb words', now());
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbother', 'email', 'rb-su-other@example.com', 'stamp', good), 'rb-su-net-59');
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at, checked_at, stopped_at, stop_how) values ((j->>'id')::uuid, 'Rbvale', array['Rbvale'], '029 9999 9853', '+642999999853', 'stopped', 'Rb words', now(), now(), now(), 'page') returning * into q;
  ok := not exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853');
  update public.report_texts set status = 'checked', checked_at = now(), proven_at = now(), stopped_at = null, stop_how = null, seen_to = now() where id = q.id;
  out := out || 'owed a first text, but stopped on another sign-up of that number, or on there: none goes: ' || (ok and not exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853')) || '; ';
  update public.report_texts set status = 'unchecked' where id = q.id;
  out := out || 'neither any more: it goes: ' || exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999853' and e->>'purpose' = 'report_first') || '; ';
  -- one more asked for whose text failed: the run sends that too (the page never says it failed)
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbfull', 'mobile', '029 9999 9852', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-60'); perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'MessageMedia said 500');
  out := out || 'one more that failed goes in the morning too: ' || (j->'send'->>'log_id' is not null and exists (select 1 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999852')) || E';\n';

  -- ── "Ask Tim to call me", more than once ──
  select * into s from public.report_signups where mobile_norm = '02999999850'; tk := public.report_token(s.id); select * into l from public.leads where id = s.lead_id;
  perform public.report_public_more(tk, 'rb-su-net-50', '{"address": ""}');
  out := out || 'the follow-up trail''s own step is not an ask: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false' and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null)) || '; ';
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); perform public.report_public_mailed(s.id, 'call', null); j2 := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}');
  out := out || 'asked: Tim told once, a repeat while his step is open is silent: ' || (j->>'call_new' = 'true' and j->'more'->>'call' = 'true' and not j2 ? 'call_new' and j2->'more'->>'call' = 'true') || '; ';
  -- long ago, and the step still open: still with Tim, on every page
  update public.report_signups set call_asked_at = now() - interval '20 days', call_mailed_at = now() - interval '20 days' where id = s.id; update public.crm_tasks set created_at = now() - interval '21 days' where lead_id = l.id and done_at is null;
  out := out || 'three weeks on with the step still open: still asked, and silent: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'true' and not public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}') ? 'call_new') || '; ';
  -- Tim ticks it: the line is back at once, though the trail's next step is already there
  perform set_config('request.jwt.claims', agent, true); perform public.agent_lead_step(l.id, jsonb_build_object('done', true, 'title', 'Rb next', 'due_on', (today + 5)::text)); perform set_config('request.jwt.claims', '', true);
  out := out || 'the step ticked, with another after it: the line is back: ' || (public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false' and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null)) || '; ';
  update public.crm_tasks set done_at = now() where lead_id = l.id and done_at is null; n := (select count(*) from public.crm_tasks where lead_id = l.id);
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); select * into s from public.report_signups where id = s.id;
  out := out || 'asked again: the time set, a new step due now, Tim emailed again, the last email''s mark let go: ' || (j->>'call_new' = 'true' and j->>'tim_email' is not null and j->'person'->>'step' = 'true' and s.call_asked_at = now() and s.call_mailed_at is null and (select count(*) from public.crm_tasks where lead_id = l.id) = n + 1
    and exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null and due_at = now()) and not public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}') ? 'call_new') || '; ';
  -- no step to read (Tim took it off, or the lead is closed): 14 days
  delete from public.crm_tasks where lead_id = l.id; update public.report_signups set call_asked_at = now() - interval '13 days' where id = s.id; ok := public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'true';
  update public.report_signups set call_asked_at = now() - interval '14 days 1 minute' where id = s.id; ok := ok and public.report_public_report(tk, 'rb-su-net-50')->'more'->>'call' = 'false';
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = l.id; insert into public.crm_tasks (title, due_at, contact_id, source, lead_id, created_at) values ('Rb left open', now(), l.contact_id, 'lead', l.id, now() - interval '30 days');
  j := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}'); j2 := public.report_public_more(tk, 'rb-su-net-50', '{"call": "true"}');
  out := out || 'no step to read: for 14 days; a closed lead: Tim told once in 14 days, with no step: ' || (ok and j->>'call_new' = 'true' and j->'person'->>'step' = 'false' and not j2 ? 'call_new' and j2->'more'->>'call' = 'true') || '; ';
  update public.leads set status = 'open', closed_at = null, closed_reason = null where id = l.id;
  out := out || 'the pages a text opens say the same: ' || (public.report_texts_page((select x from public.report_signups x where x.id = s.id))->'more'->>'call' = 'true') || E';\n';

  -- ── the emailed code never moves the texts, or Tim's call, to another number ──
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999850'; tk3 := public.report_public_text_email(tk, 'rb-su-net-50', 'rb-su-again@example.com')->>'token'; perform public.report_public_report(tk3, 'rb-su-net-61'); n := (select count(*) from public.text_log);
  j := public.report_public_texts(tk3, 'rb-su-net-61', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9897"}'); j2 := public.report_public_texts(tk3, 'rb-su-net-61', '{"call": "true", "mobile": "029 9999 9897"}');
  out := out || 'a mobile typed with the emailed link is not looked at: the texts and the call stay with the checked number, nothing is texted: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->'texts'->>'state' = 'on' and j2->>'mobile' = '029 9999 9850' and j2->>'checked' = 'true' and j2->>'hidden' = 'true'
    and n = (select count(*) from public.text_log) and (select bool_and(mobile_e164 = '+642999999850') from public.report_texts where signup_id = s.id)) || '; ';
  j := public.report_public_texts(tk3, 'rb-su-net-61', '{"stop": "true"}'); j2 := public.report_public_texts(tk3, 'rb-su-net-61', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9897"}');
  out := out || 'a stop from it is honoured, and it can never turn them back on: ' || (j->'texts'->>'state' = 'stopped' and j2 = '{"ok": false, "reason": "phone_only"}'::jsonb and (select mobile_e164 = '+642999999850' and status = 'stopped' and stop_how = 'page' and suburbs = array['Rbhill'] from public.report_texts where signup_id = s.id and kind = 'sold')) || '; ';
  -- the emailed link opened on the phone that keeps this sign-up's own code: the page is told to go on with that code, and one open is counted
  n := (select open_count from public.report_signups where id = s.id); j := public.report_public_report_kept(tk3, 'rb-su-net-61', tk);
  ok := j->>'ok' = 'true' and j->>'mine' = 'true' and jsonb_array_length(j->'rows') > 0 and j->'texts'->>'mobile' = '029 9999 9850' and not j->'texts' ? 'hidden' and j->'texts'->>'state' = 'stopped' and (select open_count from public.report_signups where id = s.id) = n + 1;
  -- another sign-up's code, none of ours, or none: as an emailed link on any other device
  for r in select * from (values (public.report_token((select x.id from public.report_signups x where x.id <> s.id and x.opened_at is not null and x.email is null limit 1))), (public.report_token((select x.id from public.report_signups x where x.id <> s.id and x.email is not null limit 1))), (repeat('Q', 43)), (tk3), (''), (null)) x(k) loop
    j2 := public.report_public_report_kept(tk3, 'rb-su-net-61', r.k); ok := ok and j2->>'ok' = 'true' and not j2 ? 'mine' and j2->'texts'->>'hidden' = 'true' and j2->'texts'->'mobile' = 'null'::jsonb;
  end loop;
  j2 := public.report_public_report_kept(repeat('Q', 43), 'rb-su-net-61', tk);
  out := out || 'the emailed link opened on the same sign-up''s own phone: it goes on with its own code; with any other code kept, as before; a link not live is no way in: ' || coalesce(ok and j2 = '{"ok": false, "reason": "closed"}'::jsonb, false) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-50', '{"suburbs": ["Rbvale"]}');
  out := out || 'their phone''s own link can: ' || (j->'texts'->>'state' = 'on' and j->'send' = 'null'::jsonb and (select mobile_e164 = '+642999999850' from public.report_texts where signup_id = s.id and kind = 'sold')) || '; ';
  j := public.report_public_texts(tk, 'rb-su-net-50', '{"stop": "true"}'); j := public.report_public_texts(tk, 'rb-su-net-50', '{"suburbs": ["Rbvale"], "mobile": "029 9999 9896"}');
  out := out || 'the phone''s own link can, once their email is proven: ' || (j->'send'->>'to' = '+642999999896' and (select mobile_e164 = '+642999999896' and status = 'waiting' from public.report_texts where signup_id = s.id and kind = 'sold')) || E';\n';

  -- ── a number typed on someone's emailed report, by someone who may not hold it ──
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbstranger', 'email', 'rb-su-stranger@example.com', 'stamp', good), 'rb-su-net-70'); tk := j->>'token'; sid := (j->>'id')::uuid; perform public.report_public_report(tk, 'rb-su-net-70');
  j := public.report_public_texts(tk, 'rb-su-net-70', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9860"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s1', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999860';
  -- waiting there: someone with another name is given a sign-up of their own, never that report's link
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9860', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-71'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s2', null);
  select * into s from public.report_signups where mobile_norm = '02999999860' and email is null;
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-71');
  out := out || 'a number waiting on the emailed report of someone with another name: a sign-up of their own, and its link opens that: ' || coalesce(s.first_name = 'Rbholder' and j->'send'->>'body' like '% sale texts in Rbvale. Tap%' and j2->>'token' = public.report_token(s.id) and j2->>'first_name' = 'Rbholder'
    and j2->>'open' = 'false' and (select count(*) from public.report_texts where mobile_e164 = '+642999999860' and kind = 'sold') = 2, false) || '; ';
  -- several waiting: the one with no email, even when only the other's text has gone, and even for the other's own name
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'email', 'rb-su-pair@example.com', 'stamp', good), 'rb-su-net-72'); perform public.report_public_report(j->>'token', 'rb-su-net-72');
  j := public.report_public_texts(j->>'token', 'rb-su-net-72', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9861"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s3', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999861';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'mobile', '029 9999 9861', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-73');
  ok := j->'send'->>'body' like '% sale texts in Rbhill. Tap%' and not exists (select 1 from public.report_signups where mobile_norm = '02999999861' and email is null); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s4', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999861';
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash) values (repeat('e', 63) || '2', 'Rbtest', 'Rbown', '029 9999 9861', '02999999861', 'online', 'texts_page', repeat('b', 64)) returning id into sid;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) values (sid, 'Rbvale', array['Rbvale'], '029 9999 9861', '+642999999861', 'waiting', 'Rb words', now()) returning * into q;
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbpair', 'mobile', '029 9999 9861', 'suburbs', jsonb_build_array('Rbdale'), 'stamp', good), 'rb-su-net-74');
  out := out || 'the same name: one more on that report, no second sign-up; several waiting: the one with no email: ' || (ok and j->'send'->>'body' like '% sale texts in Rbvale. Tap%' and (select ref_id = q.id from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  -- stopped there, never checked: not the holder's stop
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbstopper', 'email', 'rb-su-stopper@example.com', 'stamp', good), 'rb-su-net-75'); tk := j->>'token'; perform public.report_public_report(tk, 'rb-su-net-75');
  j := public.report_public_texts(tk, 'rb-su-net-75', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9862"}'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-s5', null); perform public.report_public_texts(tk, 'rb-su-net-75', '{"stop": "true"}');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');   -- texted today already: owed
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862';
  select e into j2 from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '+642999999862';
  ok := j->'send' = 'null'::jsonb and j2->>'purpose' = 'report_first'; perform public.text_log_result((j2->>'log_id')::uuid, 'rb-su-s6', null); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');
  out := out || 'a stop on a report that never checked the number keeps nobody out, on the form or in the morning''s run: ' || coalesce(ok and j->'send'->>'body' like '% sale texts in Rbvale. Tap%', false) || '; ';
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999862'; perform public.text_stop_number('+642999999862', 'reply', 'Replied: STOP');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbholder', 'last_name', 'Rbreal', 'mobile', '029 9999 9862', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-76');
  out := out || 'a stop by reply still does, everywhere: ' || (j = '{"ok": true, "later": false, "send": null}'::jsonb and (select bool_and(status = 'stopped') from public.report_texts where mobile_e164 = '+642999999862')) || E';\n';

  -- ── Anna has the emailed report, signs up by text and proves the same email, then mistypes a change of number: Bruce holds that one ──
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbanna', 'last_name', 'Rbfirst', 'email', 'rb-su-anna@example.com', 'stamp', good), 'rb-su-net-80'); perform public.report_public_report(j->>'token', 'rb-su-net-80');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbanna', 'last_name', 'Rbfirst', 'mobile', '029 9999 9864', 'suburbs', jsonb_build_array('Rbhill'), 'stamp', good), 'rb-su-net-80'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b1', null);
  tk := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-80')->>'token'; perform public.report_public_report(public.report_public_text_email(tk, 'rb-su-net-80', 'rb-su-anna@example.com')->>'token', 'rb-su-net-80');
  select * into s from public.report_signups where token_hash = public.report_token_hash(tk);
  ok := s.email is null and s.email_proven_at is not null and not public.report_signup_wall(s);
  j := public.report_public_texts(tk, 'rb-su-net-80', '{"suburbs": ["Rbhill"], "mobile": "029 9999 9865"}'); ok := ok and j->'send'->>'to' = '+642999999865'; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b2', null);
  update public.text_log set created_at = created_at - interval '2 days' where to_norm in ('+642999999864', '+642999999865');
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbbruce', 'last_name', 'Rbsecond', 'mobile', '029 9999 9865', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-81'); perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-su-b3', null);
  j2 := public.report_public_text_open(substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) '), 'rb-su-net-81'); select * into s2 from public.report_signups where mobile_norm = '02999999865';
  out := out || 'a number waiting on the sign-up of someone who proved an email another sign-up holds: a sign-up of their own, behind the wall: ' || coalesce(ok and s2.id <> s.id and s2.first_name = 'Rbbruce' and j->'send'->>'body' like '% sale texts in Rbvale. Tap%'
    and j2->>'token' = public.report_token(s2.id) and j2->>'first_name' = 'Rbbruce' and j2->>'open' = 'false' and s2.contact_id <> s.contact_id, false) || '; ';
  -- her earlier number, now someone else's: its new holder isn't taken for her either
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbcarol', 'last_name', 'Rbthird', 'mobile', '029 9999 9864', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-82');
  out := out || 'nor by the number that sign-up had before: ' || coalesce(j->'send'->>'to' = '+642999999864' and (select count(*) = 1 from public.report_signups where first_name = 'Rbcarol' and mobile_norm = s.mobile_norm and email is null), false) || E';\n';

  -- ── Tim turns texts back on for someone who asked him to ──
  delete from public.offer_hits where kind like 'report%'; ok := true; n := (select count(*) from public.text_log where status not in ('note', 'reply'));
  begin perform public.agent_report_text_start(s2.id, 'x'); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  perform set_config('request.jwt.claims', agent, true);
  ok := ok and public.agent_report_text_start(s2.id, 'x') = '{"ok": true, "again": true, "going": true}'::jsonb and public.agent_report_signups(s2.lead_id)->0->'texts'->'stop_mark' = 'null'::jsonb and not exists (select 1 from public.text_log where purpose = 'stop_lifted' and to_norm = '+642999999865');
  out := out || 'only Tim, and nothing is done for one that is on: ' || ok || '; ';
  tk2 := public.report_token(s2.id); perform public.report_public_texts(tk2, 'rb-su-net-81', '{"stop": "true"}'); update public.report_texts set seen_to = now() - interval '9 days', stopped_at = now() - interval '2 minutes 0.000001 seconds' where signup_id = s2.id;
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark'; j := public.agent_report_text_start(s2.id, mark); select * into q from public.report_texts where signup_id = s2.id;
  select count(*) = 1 and bool_and(g.body like 'Tim turned texts back on % at ' || to_char(now() at time zone 'Pacific/Auckland', 'FMHH12') || ':__' || to_char(now() at time zone 'Pacific/Auckland', 'am, FMDD Mon YYYY') || ', % (%@%)'
    and g.status = 'note' and g.ref_id is null and g.created_at = now() - interval '2 minutes') into ok from public.text_log g where g.to_norm = '+642999999865' and g.purpose = 'stop_lifted';
  out := out || 'a stop on the page: on again, with who and when noted (dated just after that stop), and no sale from before texted: ' || (ok and j = '{"ok": true, "going": true}'::jsonb and q.status = 'checked' and q.checked_at is not null and q.stopped_at is null and q.stop_how is null and q.seen_to = now() and q.suburbs = array['Rbvale']) || '; ';
  update public.text_log set created_at = created_at - interval '1 hour' where to_norm = '+642999999865' and status = 'note'; perform public.text_stop_number('+642999999865', 'reply', 'Replied: STOP'); ok := public.text_stopped('+642999999865');
  -- the newest stop's time is what his page shows; and a stop on their page while stopped already is a new one
  out := out || 'his page says when they last asked: ' || ((public.agent_report_signups(s2.lead_id)->0->'texts'->>'last_stop_at')::timestamptz = (select greatest(t.stopped_at, (select max(g.created_at) from public.text_log g where g.to_norm = t.mobile_e164 and g.purpose = 'stop')) from public.report_texts t where t.signup_id = s2.id)) || '; ';
  update public.report_texts set stopped_at = now() - interval '3 days' where signup_id = s2.id; v := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  perform public.report_public_texts(tk2, 'rb-su-net-81', '{"stop": "true"}');
  begin perform public.agent_report_text_start(s2.id, v); j := '"lifted"'::jsonb; exception when others then j := to_jsonb(sqlerrm); end;
  out := out || 'a stop on their page while stopped already is not lifted by an older screen: ' || (j #>> '{}' like 'They''ve stopped again since you opened this.%' and (select stopped_at = now() and stop_how = 'page' from public.report_texts where signup_id = s2.id)) || '; ';
  -- a stop his page wasn't showing is never lifted: this STOP came after the page stop it showed; then no value, and another
  foreach v in array array[mark, null, '', 'x'] loop
    begin perform public.agent_report_text_start(s2.id, v); ok := false; exception when others then ok := ok and sqlerrm = case when coalesce(v, '') = '' then 'This page is out of date. Reload it, then try again.' else 'They''ve stopped again since you opened this. Reload the page to see it.' end; end;
  end loop;
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  -- and a second STOP while it is stopped already, which makes no new note: only their reply is kept
  j2 := public.report_texts_reply('rb-su-stop-2', '+642999999865', 'Stop.', 'rb-su-b3');
  begin perform public.agent_report_text_start(s2.id, mark); ok := false; exception when others then ok := ok and sqlerrm like 'They''ve stopped again since you opened this.%'; end;
  perform public.report_texts_reply('rb-su-reply-3', '+642999999865', 'Thanks Tim', 'rb-su-b3'); v := mark;
  update public.text_log set created_at = now() + interval '1 second' where provider_id = 'rb-su-stop-2';
  out := out || 'nor hidden behind an older date: ' || (exists (select 1 from public.text_log where provider_id = 'rb-su-stop-2') and (public.agent_report_signups(s2.lead_id)->0->'texts'->>'last_stop_at')::timestamptz = now() + interval '1 second') || '; ';
  mark := public.agent_report_signups(s2.lead_id)->0->'texts'->>'stop_mark';
  out := out || 'a stop his page was not showing is not lifted, nor with no value: ' || (ok and j2->>'stop' = 'true' and v ~ '^[0-9a-f]{32}$' and mark ~ '^[0-9a-f]{32}$' and mark <> v and public.text_stopped('+642999999865')
    and (select count(*) = 1 from public.text_log where to_norm = '+642999999865' and purpose = 'stop_lifted') and (select status = 'stopped' from public.report_texts where signup_id = s2.id)) || '; ';
  update public.offer_settings set texts_on = false where id; ok := public.text_stopped('+642999999865');
  j := public.agent_report_text_start(s2.id, mark); update public.offer_settings set texts_on = true where id; select * into q from public.report_texts where signup_id = s2.id;
  out := out || 'a stop by reply: lifted for the number, on again (while texting is off, Tim is told none goes): ' || (ok and j = '{"ok": true, "going": false}'::jsonb and not public.text_stopped('+642999999865') and q.status = 'checked' and public.report_public_report(tk2, 'rb-su-net-81')->'texts'->>'state' = 'on') || '; ';
  update public.text_log set created_at = created_at - interval '1 hour' where to_norm = '+642999999865' and status = 'note'; perform public.text_stop_number('+642999999865', 'reply', 'Replied: STOP');
  out := out || 'and one after that still stops it: ' || (public.text_stopped('+642999999865') and (select status = 'stopped' from public.report_texts where signup_id = s2.id)) || '; ';
  -- never checked: Anna's mistyped change of number, stopped from her report
  perform public.report_public_texts(tk, 'rb-su-net-80', '{"stop": "true"}'); ok := true;
  begin perform public.agent_report_text_start(s.id, 'x'); ok := false; exception when others then ok := ok and sqlerrm like 'Their number was never checked%'; end;
  begin perform public.agent_report_text_start(gen_random_uuid(), 'x'); ok := false; exception when others then ok := ok and sqlerrm like 'Their number was never checked%'; end;
  perform set_config('request.jwt.claims', '', true);
  out := out || 'a number never checked is refused, and nothing was sent by any of this: ' || (ok and (select status = 'stopped' from public.report_texts where signup_id = s.id) and n = (select count(*) from public.text_log where status not in ('note', 'reply'))) || E';\n';

  -- ── a text the texting company refused ──
  delete from public.offer_hits where kind like 'report%'; delete from public.text_log where ref_kind = 'report_texts' and status = 'failed';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbrefused', 'mobile', '029 9999 9863', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-77'); select * into s from public.report_signups where mobile_norm = '02999999863';
  perform set_config('request.jwt.claims', agent, true); v := coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'Not sent: rb');
  v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  select * into q from public.report_texts where signup_id = s.id;
  for i in 1 .. 3 loop
    insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, error) values ('+642999999863', 'rb', 'report_first', 'report_texts', q.id, 'failed', 'MessageMedia said 403: rb');
    v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  end loop;
  perform public.text_stop_number('+642999999863', 'reply', 'Replied: STOP'); v := v || ',' || coalesce((select e->>'first_text' from jsonb_array_elements(public.agent_report_waiting()) e where e->>'id' = s.id::text), 'none');
  out := out || 'Waiting to open says a first text has not gone, and why (stopped since: none is promised): ' || (v = 'none,owed,refused,refused,gave_up,stopped' and exists (select 1 from jsonb_array_elements(public.agent_report_waiting()) e where e ? 'first_text' and e->'first_text' = 'null'::jsonb)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  j := public.report_texts_refused(); j2 := public.report_texts_refused();
  out := out || 'Tim told once a day, with how many and nobody''s name or number: ' || (j->>'tell_tim' = 'true' and j->>'tell' = 'refused' and j->>'refused' = '3' and j ? 'tim_email' and j::text !~ '9999 ?9863|Rbrefused' and j2 = '{"tell_tim": false}'::jsonb) || '; ';
  out := out || 'the limit''s own emails are not used up by it: ' || (public.report_text_cap() is null and public.report_texts_mark('warn')->>'tell' = 'warn' and public.report_texts_mark('cap')->>'tell' = 'cap' and public.report_texts_mark('refused') is null) || '; ';
  update public.offer_hits set at = at - interval '23 hours 20 minutes' where kind = 'report_text_refused'; ok := public.report_texts_mark('refused') is null;
  update public.offer_hits set at = at - interval '20 minutes' where kind = 'report_text_refused';
  out := out || 'and again from the next morning''s run, a few seconds short of a day later: ' || (ok and public.report_texts_refused()->>'tell_tim' = 'true') || E';\n';

  -- ── 068's limits, shared ──
  delete from public.offer_hits where kind like 'report%'; ok := true;
  for i in 1 .. 6 loop
    j := case when i % 2 = 0 then public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'email', 'rb-su-m' || i || '@example.com', 'stamp', good), 'rb-su-net-20')
      else public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'mobile', '029 9999 982' || i, 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-20') end;
    ok := ok and case when i <= 5 then j->>'ok' = 'true' else j->>'reason' = 'busy_network' end;
  end loop;
  out := out || 'five in ten minutes from one network, both ways in counted together: ' || ok || '; ';
  insert into public.offer_hits (kind, net) select 'report_signup', repeat('f', 64) from generate_series(1, 100);
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmany', 'mobile', '029 9999 9829', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-21');
  out := out || 'the site''s 100 sign-ups a day too, Tim told once: ' || (j->>'reason' = 'busy_site' and j->>'tell_tim' = 'true' and public.report_public_text_signup(jsonb_build_object('stamp', good), 'rb-su-net-22')->>'tell_tim' is null) || '; ';

  -- ── quick with thousands ──
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '2 days' where created_at > now() - interval '2 days';
  if (select count(*) from public.market_sales) < 2000 then
    insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) select 'Rbtown ' || (x % 60), today - (x % 300), 500000 + x, 'other', x || ' Rbmany Street', 9, now() - interval '3 hours' from generate_series(1, 2500) x;
  end if;
  delete from public.report_cache where id = 1; perform public.report_cache_fresh();
  insert into public.report_signups (token_hash, first_name, last_name, mobile, mobile_norm, via, way_in, net_hash, last_sent_at)
    select encode(extensions.digest('rb-su-' || x, 'sha256'), 'hex'), 'Rbtest', 'Rbthousand', '02977' || (10000 + x), '02977' || (10000 + x), 'online', 'texts_page', repeat('b', 64), now() from generate_series(1, 3000) x;
  insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at) select x.id, 'Rbvale', array['Rbvale'], x.mobile, '+64' || substr(x.mobile_norm, 2), 'waiting', 'Rb words', now() from public.report_signups x where x.last_name = 'Rbthousand';
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, sent_at, created_at) select x.mobile_e164, 'rb', 'report_first', 'report_texts', x.id, 'sent', now(), now() - interval '2 days' from public.report_texts x where x.mobile_e164 like '+642977%' and x.mobile_e164 > '+64297710300';
  t0 := clock_timestamp();
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbquick', 'mobile', '029 9999 9830', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', good), 'rb-su-net-23');
  out := out || 'one sign-up among 3,000, with thousands of sales, under a second: ' || (j->'send'->>'log_id' is not null and clock_timestamp() - t0 < interval '1 second') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's); ';
  -- the morning run comes on a connection of its own: without this it would reuse the plans made above for a table of a few texts (on live, whose
  -- tables are known to be small, that took over a minute)
  discard plans;
  t0 := clock_timestamp(); j := public.report_texts_run();
  out := out || 'a run with 300 first texts owed: 199 go (one went above), in under 5 seconds: ' || (jsonb_array_length(j->'texts') = 199 and j->>'limit' = '200' and clock_timestamp() - t0 < interval '5 seconds') || ' (' || round(extract(epoch from clock_timestamp() - t0)::numeric, 2) || 's);';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' or out is null then 'PROBLEMS: ' || coalesce((select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g'))::text, 'a check gave no answer') else 'all checks passed' end || E'\n' || coalesce(out, '');
  raise exception 'ROLLBACK %', out;
end $t$;
