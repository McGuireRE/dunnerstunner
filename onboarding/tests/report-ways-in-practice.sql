set local statement_timeout = '30s';
-- Rollback test for migration 110 (tests/report-ways-in-rollback.js puts the migration inside the block). One statement applies it, runs the
-- checks and then raises, which undoes it all: nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong; the first line
-- counts them. Everything it adds is invented (people named Rwtest, emails at example.com, suburbs Rwvale and Rwhill, mobiles 029 9999 97xx).
-- Texting is on inside the block only; nothing is texted or emailed (the database only hands them to the door, which never sees these). On live:
-- at a quiet time, away from 10am and from each quarter hour, as 078's. It waits at most 3 seconds for any lock, then stops with nothing done.
-- First the ordinary journeys, each ending in one person and one lead with everything on them; then the unfriendly ones.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; j3 jsonb; r record; s public.report_signups; s2 public.report_signups; s3 public.report_signups; l public.leads; l2 public.leads; c public.crm_contacts; pl public.person_links; q public.report_texts;
  today date := (now() at time zone 'Pacific/Auckland')::date; stamp text; tk text; tk2 text; mt text; snap text; cid uuid; lid uuid; n int; tr text[]; ph text[];
  mine text[] := array['report_public_signup', 'report_signup_guard', 'report_signup_wall', 'report_signup_join', 'report_email_proven', 'report_public_report', 'report_public_report_kept', 'report_public_more', 'report_public_texts', 'report_texts_shown',
    'report_texts_page', 'report_public_text_open', 'report_text_proven', 'report_text_page_stopped', 'report_public_text_email', 'report_public_mailed', 'agent_report_signups', 'agent_report_follow', 'agent_report_moves'];
  helpers text[] := array['report_tag_reader', 'report_signup_known', 'report_mail_code', 'report_phone_only', 'report_seen', 'report_texts_hidden', 'report_call_now', 'report_email_typed', 'report_signup_own', 'report_name_key', 'report_other', 'report_joined', 'report_greet', 'report_link_send',
    'report_lead_line', 'report_known_note', 'report_phone_moved', 'report_known_step', 'report_texts_apart', 'report_repeat_join', 'report_texts_row', 'report_texts_rows', 'report_net_full', 'report_net_text', 'report_text_quiet', 'report_text_unsent'];
  doors text[] := array['report_public_open_from', 'report_public_photos_from', 'report_public_notice'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; others_after text; meta_before text; meta_after text; trg_before text; trg_after text; rows_before text; rows_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from (values ('agent_report_follow', '53270212f0d20be86177dc64bdec49a0'), ('agent_report_moves', 'a7bd9b1c437dfc14c46de8b12a736506'), ('agent_report_signups', '1c12b282e79d75c291d7af75b86c766e'), ('report_email_proven', '7876bfe8b631155cdacf67cd3011bb44'), ('report_public_mailed', '655e4cfc1182e9d6523a3294f85ff650'), ('report_public_more', 'e21c8040295904fbda3c163e7f5486f2'), ('report_public_report', '6c942ceee35aa315044f05f225266139'), ('report_public_report_kept', '3dd2a3a688c5258058a7227e89173182'), ('report_public_signup', 'e37e8a1afc42cd954378cd08d736b6d6'), ('report_public_text_email', 'cbaed427990681e8ae93d414bd76dd6f'), ('report_public_text_open', '684e3849ee6c5f5927c59226e41a75eb'), ('report_public_texts', '98c6940487eb4ab373d5dbaca444f1c2'), ('report_signup_guard', '2cadc4b871855c8183c365e078fd159f'), ('report_signup_join', '46bd224d2b3eab138d7c639dee84a84b'), ('report_signup_wall', '3265cca37614ddd31b3a19cdd49ef61c'), ('report_text_page_stopped', '34b45949b3bcf42fac9a9a4a4a9f0a53'), ('report_text_proven', 'bc1064a2e61be88356c8f2a4f82469b4'), ('report_texts_page', 'a5fe549c73bb5c8a5c1f7bfa939f1e61'), ('report_texts_shown', 'c406c2d80d5b5795dfb46b6edf5e4219')) x(n, m) where (select string_agg(md5(p.prosrc), ',') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.n) is distinct from x.m) then
    raise exception 'STOPPED: one of the functions is not the body 110 was written from, so nothing was run'; end if;
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers || doors)) then raise exception 'STOPPED: 110 is here already'; end if;
  -- 105's, which goes on before 110 on live (the stand-in may not have it yet)
  if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'agent_person_signups' and md5(p.prosrc) <> '097fd6a7cfa54fe983bb677d52242752') then raise exception 'agent_person_signups is not the one 110 was written from'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_person_signups' and p.proname <> all (mine);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into rows_before from public.report_signups x;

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
  select s.* from public.report_signups s join public.leads l on l.id = s.lead_id and l.status = 'open' where s.repeat_of is null
    and ((s.email = p_email and s.opened_at is not null) or (s.email_ask = p_email and (s.email_proven_at is not null or s.instant_at is not null)))
   order by (s.email is not distinct from p_email) desc, (s.email_proven_at is not null) desc, s.created_at, s.id limit 1
$$;
create or replace function public.report_mail_code(s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when k.email_token_hash is null then public.report_token(k.id) else public.report_email_token(k.id, k.email_ask) end from public.report_signups k where k.id = coalesce(s.repeat_of, s.id)
$$;
create or replace function public.report_phone_only(p_token text, s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.instant_at is not null and s.token_hash = public.report_token_hash(p_token) and (s.email_proven_at is null or s.phone_says is not null)
$$;
create or replace function public.report_seen(p_token text, s public.report_signups) returns public.report_signups language sql stable security definer set search_path to 'public' as $$
  select (jsonb_populate_record(s, case when s.phone_says is not null and s.token_hash = public.report_token_hash(p_token) then s.phone_says || '{"email": null, "email_proven_at": null, "consent": false}' else '{}' end)).*
$$;
create or replace function public.report_texts_row(p_token text, s public.report_signups, p_call boolean default false) returns uuid language sql stable security definer set search_path to 'public' as $$
  select case when s.texts_row is null then s.id when public.report_phone_only(p_token, s) then s.texts_row
    else coalesce((select x.signup_id from public.report_texts x where x.signup_id in (s.id, s.texts_row) and (p_call or x.kind = 'sold')
      order by not p_call and x.status = 'stopped', not p_call and s.token_hash = public.report_token_hash(p_token) and x.status <> 'checked', (x.signup_id = s.texts_row) = (s.token_hash = public.report_token_hash(p_token)) desc limit 1), s.id) end
$$;
create or replace function public.report_texts_hidden(p_token text, s public.report_signups, p_call boolean default false) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.token_hash <> public.report_token_hash(p_token) and (s.mobile is not null or exists (select 1 from public.report_texts x where x.signup_id = public.report_texts_row(p_token, s, p_call) and not x.by_mail))
$$;
create or replace function public.report_call_now(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.report_call_open(case when s.repeat_of is null then s else jsonb_populate_record(s, jsonb_build_object('lead_id', (select k.lead_id from public.report_signups k where k.id = s.repeat_of))) end)
$$;
create or replace function public.report_email_typed(s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when s.email is null and s.email_proven_at is null and s.instant_at is not null
    and not exists (select 1 from public.report_signups o where o.lead_id = s.lead_id and o.id <> s.id and public.report_signup_email(o) = s.email_ask) then s.email_ask end
$$;
create or replace function public.report_signup_own(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.crm_contacts x where x.id = p_contact and x.created_at >= s.created_at)
     and not exists (select 1 from public.crm_contacts d where d.custom->>'joined_to' = p_contact::text)
$$;
create or replace function public.report_name_key(s public.report_signups) returns text language sql immutable set search_path to 'public' as $$
  select regexp_replace(normalize(lower(s.first_name || '|' || s.last_name), NFKD), '[\u0300-\u036f\s]', '', 'g')
$$;
create or replace function public.report_other(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.report_signups k where k.id = s.repeat_of and public.report_name_key(k) <> public.report_name_key(s))
$$;
create or replace function public.report_joined(s public.report_signups) returns boolean language sql stable security definer set search_path to 'public' as $$
  select s.repeat_of is not null and s.email_proven_at is not null and not public.report_other(s)
$$;
create or replace function public.report_texts_rows(p_token text, s public.report_signups) returns uuid[] language sql stable security definer set search_path to 'public' as $$
  select case when public.report_phone_only(p_token, s) or public.report_other(s) then array[public.report_texts_row(p_token, s)]
    else (select array_agg(x.id) from public.report_signups k join public.report_signups x on x.id in (k.id, k.texts_row) or (x.repeat_of = k.id and public.report_joined(x))
        where k.id = coalesce(s.repeat_of, s.id) or (k.repeat_of is null and public.report_name_key(k) = public.report_name_key(s)
          and public.report_signup_email(k) = (select public.report_signup_email(b) from public.report_signups b where b.id = coalesce(s.repeat_of, s.id)))) end
$$;
create or replace function public.report_greet(p_token text, s public.report_signups) returns text language sql stable security definer set search_path to 'public' as $$
  select case when (s.token_hash = public.report_token_hash(p_token) and s.email_token_hash is not null)
    or not exists (select 1 from public.report_signups r where (r.email = coalesce(s.email, s.email_ask) or r.email_ask = coalesce(s.email, s.email_ask)) and public.report_name_key(r) <> public.report_name_key(s)) then s.first_name end
$$;
create or replace function public.report_link_send(s public.report_signups) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare mailn text := public.offer_net('mail:' || s.email_ask); capped boolean := public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3;
begin
  if not capped then perform public.report_hit('report_send', mailn); end if;
  return jsonb_build_object('ok', true, 'send', not capped, 'id', s.id, 'phone', public.report_token(s.id), 'token', public.report_mail_code(s),
    'first_name', (select public.report_greet(null, k) from public.report_signups k where k.id = coalesce(s.repeat_of, s.id)), 'email', s.email_ask, 'contact', public.report_look()->'contact') || case when capped then jsonb_build_object('reason', 'already_sent') else '{}'::jsonb end;
end $$;
create or replace function public.report_text_quiet(p_e164 text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.report_text_page_stopped(p_e164) and not exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'checked')
$$;
create or replace function public.report_text_unsent(p_req uuid, p_e164 text, p_purpose text) returns void language sql security definer set search_path to 'public' as $$
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status) values (p_e164, 'No text went: whoever has this number has stopped these texts.', p_purpose, 'report_texts', p_req, 'note')
$$;
create or replace function public.report_net_full(n text, nw text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.offer_hit_count('report_signup', n, null, interval '10 minutes') + public.offer_hit_count('report_spam', n, null, interval '10 minutes') >= 5
      or public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 10
      or (nw is not null and public.offer_hit_count('report_wide', nw, null, interval '1 day') >= 20)
$$;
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
create or replace function public.report_lead_line(p_lead uuid, p_line text) returns void language plpgsql security definer set search_path to 'public' as $$
declare nt text; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select coalesce(x.notes, '') into nt from public.leads x where x.id = p_lead for no key update nowait;
  if nt is null or position(pre || p_line in nt) > 0 or length(nt) > 15000 or (length(nt) - length(replace(nt, pre, ''))) / length(pre) >= 10 then return; end if;
  update public.leads set notes = concat_ws(E'\n', nullif(nt, ''), pre || p_line) where id = p_lead;
exception when lock_not_available then null;
end $$;
create or replace function public.report_known_note(s public.report_signups, p_words text default null) returns void language sql security definer set search_path to 'public' as $$
  select public.report_lead_line((select k.lead_id from public.report_signups k where k.id = s.repeat_of), case when exists (select 1 from public.report_signups k where k.texts_row = s.id) then ': another number from the phone that signed up.'
    else case when s.email_proven_at is null then ', not' else ',' end || ' confirmed: another phone gave the email ' || s.email_ask || ' as ' || s.first_name || ' ' || s.last_name || '.' end || coalesce(' It ' || left(p_words, 700), ''))
$$;
create or replace function public.report_phone_moved(p_old text, s public.report_signups) returns void language plpgsql security definer set search_path to 'public' as $$
declare o public.report_signups; k public.report_signups; cid uuid;
begin
  select * into o from public.report_signups where token_hash = public.report_token_hash(p_old) and instant_at is not null and email_ask <> s.email_ask;
  select * into k from public.report_signups where id = coalesce(o.repeat_of, o.id);
  if k.lead_id is null then return; end if;
  perform public.report_lead_line(k.lead_id, ': the phone that gave the email ' || o.email_ask || ' as ' || o.first_name || ' ' || o.last_name || ' has since given another email, ' || s.email_ask || '.');
  if s.lead_id is null or public.report_other(o) then return; end if;
  select x.id into cid from public.crm_contacts x where x.id in (k.contact_id, (select l.contact_id from public.leads l where l.id = k.lead_id)) and x.archived_at is null and x.id <> s.contact_id
   order by x.id = k.contact_id desc limit 1 for key share nowait;
  if cid is not null then
    update public.person_links set doubt = 'Same phone as ' || o.first_name || ' ' || o.last_name || ', who first gave another email. Check whether they are the same person.', doubt_contact_id = cid, updated_at = now()
     where source = 'lead' and source_id = s.lead_id and doubt is null;
  end if;
exception when lock_not_available then null;
end $$;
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
create or replace function public.report_texts_apart(p_id uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare nid uuid := gen_random_uuid();
begin
  insert into public.report_signups (id, token_hash, first_name, last_name, via, way_in, tag, net_hash, email_ask, email_token_hash, email_asked_at, instant_at, opened_at, repeat_of)
  select nid, public.report_token_hash(public.report_token(nid)), x.first_name, x.last_name, x.via, 'report', x.tag, x.net_hash, x.email_ask, public.report_token_hash(public.report_email_token(nid, x.email_ask)), now(), now(), now(), x.id from public.report_signups x where x.id = p_id and x.phone_says is not null and x.texts_row is null;
  if found then update public.report_signups set texts_row = nid where id = p_id; end if;
end $$;
create or replace function public.report_repeat_join(p_id uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare x public.report_signups; k public.report_signups; r public.report_texts; other boolean; asked boolean; p jsonb; w text;
begin
  select * into x from public.report_signups where id = p_id for update nowait;
  select * into k from public.report_signups where id = x.repeat_of for update nowait;
  if k.lead_id is null then return; end if;
  perform 1 from public.leads where id = k.lead_id for no key update nowait;
  other := public.report_other(x);
  if x.more_at is not null and not other then
    asked := public.report_call_now(x) and not public.report_call_now(k);
    p := jsonb_strip_nulls(jsonb_build_object('address', nullif(x.address, ''), 'timing', case when k.timing is null then x.timing end, 'call', case when asked then 'true' end, 'away', case when k.own_away is null then x.own_away end)
      || case when k.own_home is null and x.own_home like 'in %' then jsonb_build_object('own', 'here', 'own_in', substr(x.own_home, 4)) when k.own_home is null then jsonb_build_object('own', x.own_home) else '{}' end);
    if p <> '{}' and public.report_public_more(public.report_mail_code(k), '', p)->>'ok' is distinct from 'true' then raise exception using errcode = 'lock_not_available', message = 'The lead is busy'; end if;
    if asked then update public.report_signups set call_asked_at = x.call_asked_at, call_mailed_at = x.call_mailed_at, call_mail_error = x.call_mail_error where id = k.id; end if;
  end if;
  if x.call_asked_at is not null then perform public.report_known_step(x, true); end if;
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
  select x || jsonb_build_object('call_mobile', y->'call_mobile', 'call_checked', y->'call_checked')
      || case when public.report_phone_only(p_token, s) and s.phone_says ? 'tx_suburbs' then jsonb_build_object('suburbs', s.phone_says->'tx_suburbs', 'suburb', s.phone_says->'tx_suburbs'->0) else '{}'::jsonb end
      || case when public.report_texts_hidden(p_token, s) then jsonb_build_object('mobile', null, 'call_mobile', null, 'hidden', true) else '{}'::jsonb end
    from public.report_texts_state(public.report_texts_row(p_token, s)) x, public.report_texts_state(public.report_texts_row(p_token, s, true)) y
$function$;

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
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null
   where id = any (array(select x.id from public.report_signups x where x.email_proven_at is null and x.instant_at is null and x.email_asked_at < now() - interval '30 days' for update skip locked));   -- 110: never one whose report opened at once: that link is theirs to keep   -- (once, not for each row)
  if public.report_net_full(n, nw) then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;   -- 110: the same limits, in one place, for the texts card too (report_net_text)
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
  s public.report_signups; nid uuid;   -- 110: the emailed link is made in report_link_send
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
        if k.id is not null and k.archived_at is null and (public.report_signup_reach(s, k.id) or (s.instant_at is not null and s.way_in = 'report')) then c := k; end if;   -- 110: the form's own person had no email to know them by; Tim's "Same person" says who they are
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
    contact_id = case when onlead then c.id else contact_id end,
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
  if public.report_joined(s) then
    perform public.report_repeat_join(s.id);
    r := public.report_public_report(public.report_mail_code(s), p_net);
    if r->>'ok' = 'true' and exists (select 1 from public.report_texts x where x.signup_id = s.id) then r := r || jsonb_build_object('texts', public.report_texts_state(s.id)); end if;   -- its own number, which could not be made one with theirs
    return r;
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
  v := public.report_seen(p_token, s);   -- 110: the row as this code may see it
  select * into w from public.report_window();
  perform public.report_cache_fresh();
  if public.report_signup_wall(s) then
    return jsonb_build_object('ok', true, 'limited', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on) || public.report_texts_page(s);
  end if;
  select c.rows into r from public.report_cache c where c.id = 1;
  return jsonb_build_object('ok', true, 'first_name', public.report_greet(p_token, s), 'from', w.from_on, 'to', w.to_on, 'rows', coalesce(r, '[]'::jsonb), 'groups', public.report_groups(),
    'look', public.report_look(), 'consent_ask', public.report_consent_ask(),
    'more', jsonb_build_object('address', v.address <> '', 'timing', v.timing, 'call', public.report_call_now(v), 'consent', v.consent, 'wants', v.wants_update, 'off', v.lead_id is null and v.repeat_of is null, 'email', public.report_signup_email(v) is not null),   -- 071: a comma, not the end
    'texts', public.report_texts_shown(p_token, s))
    || case when s.tell_tim then jsonb_build_object('notice', true) else '{}'::jsonb end   -- 110: for the door (report_public_notice), which takes it out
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
    update public.report_signups set phone_says = null where id = x.id and phone_says is not null;
    update public.report_texts set by_mail = false where signup_id = x.id and by_mail;
    if x.texts_row is not null then   -- its own number, if it gave one meanwhile (report_texts_apart), is theirs too: on the sign-up when that has none, else beside it
      update public.report_signups set email_proven_at = now() where id = x.texts_row and email_proven_at is null; perform public.report_repeat_join(x.texts_row);
    end if;
    return j || jsonb_build_object('mine', true, 'texts', public.report_texts_shown(p_kept, public.report_by_token(p_kept)));
  elsif x.repeat_of = y.id then
    other := public.report_other(x);
    if x.email_proven_at is null then
      update public.report_signups set email_proven_at = now(), tell_tim = other and exists (select 1 from public.leads l where l.id = y.lead_id and l.status <> 'open') where id = x.id returning * into x;
      if x.tell_tim then update public.report_signups set tell_tim = false where id = y.id and email_proven_at = now(); end if;
    end if;
    perform public.report_repeat_join(x.id);
    return public.report_public_report(p_kept, p_net) || case when other or exists (select 1 from public.report_signups z where z.id = x.id and (z.more_at is not null or exists (select 1 from public.report_texts t where t.signup_id = z.id))) then jsonb_build_object('mine', true) else '{}'::jsonb end;
  elsif x.instant_at is not null and x.repeat_of is null and x.email_proven_at is null and x.email_ask = public.report_signup_email(y) then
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
  for i in 1 .. 8 loop
    begin
      if not public.report_text_checked(g.id, r.id) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
      select * into r from public.report_texts where id = r.id; select * into s from public.report_signups where id = r.signup_id;   -- 110: the request may have joined another sign-up (report_repeat_join)
      if r.proven_at is null then perform public.report_text_proven(r.id); end if;
      if s.opened_at is null then perform public.report_signup_join(s.id); end if;
      exit;
    exception when lock_not_available then
      if i = 8 then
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
  select * into s from public.report_signups where id = r.signup_id for update nowait;
  select * into r from public.report_texts where id = p_req for update nowait;
  if r.checked_at is null or r.proven_at is not null or r.status = 'stopped' then return false; end if;
  mn := public.crm_norm_value('mobile', r.mobile);
  keep_old := not r.by_mail and s.mobile is not null and s.mobile_norm is distinct from mn
    and not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false);
  if s.lead_id is not null and s.contact_id is not null then
    select * into l from public.leads where id = s.lead_id for no key update nowait;
    select * into c from public.crm_contacts where id = s.contact_id for no key update nowait;
    perform 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id for no key update nowait;
    isnew := c.id is not null and c.archived_at is null and c.created_at >= s.created_at
      and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.contact_id = c.id and x.matched_by = 'new');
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
  if public.report_email_ok(em) then perform pg_advisory_xact_lock(hashtext('report-signup:' || em)); end if;
  s := public.report_by_token(p_token); select * into s from public.report_signups where id = s.id for no key update;   -- 110
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if not public.report_signup_wall(s) and not public.report_phone_only(p_token, s) then return jsonb_build_object('ok', true, 'open', true, 'send', false, 'phone', p_token); end if;
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;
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
  if public.report_joined(s) and not exists (select 1 from public.report_texts x where x.signup_id = s.id) then return public.report_public_texts(public.report_mail_code(s), p_net, p); end if;
  if coalesce(p->>'stop', '') <> 'true' then perform pg_advisory_xact_lock(hashtext('report-net:' || n)); end if;   -- 110: the network's, for report_net_text: before any row, as the forms take it
  select * into s from public.report_signups where id = s.id for update;   -- 110: read again, now it is held
  o := s; ids := public.report_texts_rows(p_token, s);
  mail_ := s.token_hash <> public.report_token_hash(p_token); sig := 'sig:' || s.id::text || case when mail_ then ':mail' else '' end;   -- 110: each code its own 3 a day, so neither hears of the other's
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  if coalesce(p->>'stop', '') = 'true' then
    perform pg_advisory_xact_lock(hashtext('text-stop:' || q.m)) from (select distinct x.mobile_e164 m from public.report_texts x where x.signup_id = any (ids) and x.kind = 'sold' order by 1) q;
    rid := public.report_texts_row(p_token, s);
    update public.report_texts x set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where x.kind = 'sold' and (x.signup_id = rid or (x.status <> 'stopped' and (x.signup_id = any (ids)
      or exists (select 1 from public.report_texts y where y.signup_id = any (ids) and y.kind = 'sold' and y.checked_at is not null and y.mobile_e164 = x.mobile_e164))));
    return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', null);   -- 078
  end if;
  ids := array(select x.id from public.report_signups x join public.report_signups b on b.id = coalesce(x.repeat_of, x.id) where x.id = any (ids) and (public.report_phone_only(p_token, o) or (x.id = o.id and not mail_) or (b.phone_says is null and (b.instant_at is not null or b.email_token_hash is null))
    or x.id not in (b.id, coalesce(b.texts_row, b.id)) or exists (select 1 from public.report_texts t where t.signup_id = x.id and t.by_mail)));
  if public.report_texts_hidden(p_token, s, call_) then hid := jsonb_build_object('hidden', true); end if;   -- 078. 110: in one place
  rid := public.report_texts_row(p_token, s, call_);
  if rid <> s.id then select * into s from public.report_signups where id = rid for update; perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text)); end if;   -- 110: the companion row (report_texts_apart)
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  mo := case when public.report_signup_wall(s) or hid ? 'hidden' then '' else btrim(coalesce(p->>'mobile', '')) end;
  if mail_ and mo <> '' then perform public.report_texts_apart(o.id); end if;   -- 110
  if call_ then
    if mo = '' then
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
    if on_ and coalesce(p->>'ready', '') <> 'false' and c.status in ('waiting', 'unchecked') and nhits < 3 and not public.text_stopped(e164)   -- 071 (third review): ready
       and not exists (select 1 from public.text_log x join public.report_texts rt on rt.id = x.ref_id where x.ref_kind = 'report_texts' and rt.signup_id = s.id and x.to_norm = e164
                         and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and (x.status <> 'note' or quiet))   -- 110: a note
       and not exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and (x.status <> 'note' or quiet) and x.created_at > now() - interval '1 day') then   -- 110: a note
      cap := public.report_text_cap();
      if cap is null and not public.report_net_text(o, n, nw) then null;   -- 110: the network's limits (the forms' own): the call is still kept for Tim, with no text
      elsif cap is null and quiet then perform public.report_text_unsent(c.id, e164, 'report_call');   -- 110
      elsif cap is null then
        code := public.report_text_code();
        fname := public.report_text_gsm(coalesce(public.report_greet(p_token, o), ''));   -- 110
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
  if public.offer_hit_count('report_texts', sig, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_texts'); end if;
  if mo = '' and r.id is not null then mo := r.mobile; end if;
  e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  if public.text_stopped(e164) then return jsonb_build_object('ok', false, 'reason', 'number_stopped'); end if;   -- (review) for good, from any sign-up
  was := r.suburbs;   -- 110
  ents := public.report_text_pick(p, r.suburbs);   -- 078: 077's checks, shared with the sale texts' sign-up
  ent := ents[1];
  newnum := r.id is null or r.mobile_e164 <> e164;
  proven := (not newnum and r.checked_at is not null) or exists (select 1 from unnest(ids) x where public.report_text_proven_by(x, e164));   -- 110: or on any other phone of theirs
  quiet := not proven and public.report_text_quiet(e164);   -- 110: someone else's, stopped
  recent := r.id is not null and exists (select 1 from public.text_log x where x.ref_kind = 'report_texts' and x.ref_id = r.id and x.to_norm = e164
    and x.purpose = 'report_first' and x.status <> 'failed' and (x.status <> 'note' or quiet) and x.created_at > now() - interval '30 days');   -- 110: a note
  owed := newnum or r.status in ('stopped', 'unchecked') or (r.status = 'waiting' and not recent);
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
  if r.id is null then
    insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to, by_mail)
    values (s.id, 'sold', ent, ents, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now(), mail_ and o.phone_says is not null) returning * into r;   -- (third review) proven
  elsif newnum then
    if r.status = 'stopped' and r.checked_at is not null then insert into public.text_log (to_norm, body, purpose, status, created_at) values (r.mobile_e164,
      left('Stopped on their report, which has given another mobile since.' || coalesce(' Said yes ' || to_char(r.consent_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY, HH24:MI') || ': ' || r.consent_words, ''), 1600), 'page_stop', 'note', r.stopped_at); end if;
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
  if not newnum and mail_ and o.phone_says is not null and not r.by_mail and not o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says || jsonb_build_object('tx_suburbs', to_jsonb(was)) where id = o.id;
  elsif not mail_ and o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says - 'tx_suburbs' where id = o.id; end if;
  if first_ and quiet then perform public.report_text_unsent(r.id, e164, 'report_first');   -- 110
  elsif first_ then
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
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null and not po then   -- 110: nor from a phone that never opened its link. 078: the update is an email, so never without one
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
    lines := lines || case ow when 'elsewhere' then ' Owns a home elsewhere in Dunedin.' when 'no' then ' Doesn''t own a home in Dunedin.' else ' Owns a home ' || ow || '.' end;
  end if;
  if aw is distinct from s.own_away and aw is not null then
    update public.report_signups set own_away = aw where id = s.id returning * into s;
    lines := lines || case aw when 'yes' then ' Owns a home outside Dunedin.' else ' Doesn''t own a home outside Dunedin.' end;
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
    if not public.report_call_open(v) then   -- 110: v: an ask through the emailed link is not one the phone was told of, so its own still reaches Tim. 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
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
    perform public.report_known_step(x) from public.report_signups x where x.id = p_id and x.repeat_of is not null and not public.report_joined(x) and public.report_call_now(x);
  elsif p_kind = 'closed' then   -- 110: Tim knows (report_public_notice). When the email didn't go, the next opening tries again
    update public.report_signups set tell_tim = false where id = p_id and p_error is null;
  end if;
end $function$;

create or replace function public.report_public_notice(p_token text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare s public.report_signups := public.report_by_token(p_token);
begin
  if s.id is null then return '[]'::jsonb; end if;
  update public.report_signups x set tell_tim = false from public.report_signups k join public.leads l on l.id = k.lead_id where x.tell_tim and k.id = coalesce(x.repeat_of, x.id) and l.status = 'open' and public.report_signup_email(x) = public.report_signup_email(s);
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.first_name || ' ' || x.last_name, 'lead_name', case when x.repeat_of is not null then k.first_name || ' ' || k.last_name end, 'email', public.report_signup_email(x), 'lead_id', k.lead_id, 'tim_email', (select nullif(p.email, '') from public.site_profile p where p.id)) order by x.created_at), '[]'::jsonb)
    from public.report_signups x join public.report_signups k on k.id = coalesce(x.repeat_of, x.id) where x.tell_tim and public.report_signup_email(x) = public.report_signup_email(s));
end $$;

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

revoke all on function public.report_tag_reader(text), public.report_signup_known(text), public.report_mail_code(public.report_signups), public.report_phone_only(text, public.report_signups),
  public.report_seen(text, public.report_signups), public.report_texts_hidden(text, public.report_signups, boolean), public.report_texts_row(text, public.report_signups, boolean), public.report_texts_rows(text, public.report_signups),
  public.report_net_full(text, text), public.report_net_text(public.report_signups, text, text), public.report_text_quiet(text), public.report_text_unsent(uuid, text, text), public.report_call_now(public.report_signups), public.report_email_typed(public.report_signups),
  public.report_signup_own(public.report_signups, uuid), public.report_name_key(public.report_signups), public.report_other(public.report_signups), public.report_joined(public.report_signups),
  public.report_greet(text, public.report_signups), public.report_link_send(public.report_signups), public.report_lead_line(uuid, text), public.report_known_note(public.report_signups, text), public.report_phone_moved(text, public.report_signups),
  public.report_known_step(public.report_signups, boolean), public.report_texts_apart(uuid), public.report_repeat_join(uuid) from public, anon, authenticated, service_role;
revoke all on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]), public.report_public_notice(text) from public, anon, authenticated;
grant execute on function public.report_public_open_from(text, text), public.report_public_photos_from(text, text, uuid[]), public.report_public_notice(text) to service_role;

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

  -- ── what it changes, and what it leaves ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'agent_person_signups' and p.proname <> all (mine || helpers || doors);
  select string_agg(p.oid::regprocedure::text || p.proowner || coalesce(p.proacl::text, '') || p.prosecdef || coalesce(p.proconfig::text, '') || p.provolatile::text, ',' order by p.oid) into meta_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) || (select md5(string_agg(to_jsonb(x)::text, '|' order by x.schemaname, x.tablename, x.policyname)) from pg_policies x) into trg_after from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg((to_jsonb(x) - array['instant_at', 'repeat_of', 'phone_says', 'texts_row', 'tell_tim'])::text, '|' order by x.id), '')) into rows_after from public.report_signups x;
  if coalesce((others_before = others_after), false) then out := out || 'no other function changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO OTHER FUNCTION CHANGED IS WRONG; '; end if; if coalesce((has_function_privilege('authenticated', 'public.agent_person_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_person_signups(uuid)', 'execute')), false) then out := out || 'the person page''s own (105): signed-in only; '; good := good + 1; else bad := bad + 1; out := out || 'THE PERSON PAGE''S OWN (105): SIGNED-IN ONLY IS WRONG; '; end if;
  if coalesce((meta_before = meta_after), false) then out := out || 'the changed ones keep their owner, grants and security; '; good := good + 1; else bad := bad + 1; out := out || 'THE CHANGED ONES KEEP THEIR OWNER, GRANTS AND SECURITY IS WRONG; '; end if;
  if coalesce((trg_before = trg_after), false) then out := out || 'no trigger or policy changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO TRIGGER OR POLICY CHANGED IS WRONG; '; end if;
  if coalesce((rows_before = rows_after and not exists (select 1 from public.report_signups where instant_at is not null or repeat_of is not null or phone_says is not null or texts_row is not null or tell_tim) and not exists (select 1 from public.report_texts where by_mail)), false) then out := out || 'every sign-up from before is as it was; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY SIGN-UP FROM BEFORE IS AS IT WAS IS WRONG; '; end if;
  if coalesce(((select count(*) = 3 and bool_and(has_function_privilege('service_role', p.oid, 'execute')) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (doors))), false) then out := out || 'the three for the door are the service role''s only; '; good := good + 1; else bad := bad + 1; out := out || 'THE THREE FOR THE DOOR ARE THE SERVICE ROLE''S ONLY IS WRONG; '; end if;
  if coalesce(((select count(*) = cardinality(helpers) and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (helpers))), false) then out := out || 'nobody can call the small ones; '; good := good + 1; else bad := bad + 1; out := out || 'NOBODY CAN CALL THE SMALL ONES IS WRONG; '; end if;

  -- ── room to work in ──
  update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  delete from public.offer_hits where kind like 'report%';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rwvale', today - 3, 612000, 'other', '21 Rwexample Street', 24, now() - interval '3 hours'), ('Rwhill', today - 5, 700000, 'other', '1 Rwhill Road', 10, now() - interval '3 hours');
  delete from public.report_cache where id = 1;
  stamp := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);

  -- the shorthands these checks use, in the session's own temporary schema: the form; a sale text's link opened; what Tim sees on a lead; and how a
  -- journey ended: people, leads, sign-ups listed on the lead, open steps, and anything there that says "not confirmed", "another phone" or "same person"
  create function pg_temp.rw_in(ln text, em text, net text, fn text default 'Rwtest') returns jsonb language sql as $f$
    select public.report_public_signup(jsonb_build_object('first_name', fn, 'last_name', ln, 'email', em, 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), net) $f$;
  -- "Use a different email": the same form, with the code this phone had
  create function pg_temp.rw_form2(old text, ln text, em text, net text, fn text default 'Rwtest') returns jsonb language sql as $f$
    select public.report_public_signup(jsonb_build_object('first_name', fn, 'last_name', ln, 'email', em, 'old', old, 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), net) $f$;
  -- does an answer show a made-up mobile (029 9999 dddd)? The last four digits anywhere but in the public sales rows, whose thousands of random ids hold
  -- any four digits by chance on live; and the whole number anywhere at all
  create function pg_temp.rw_shows(x jsonb, d text) returns int language sql as $f$
    select position(d in (x - 'rows')::text) + position('2999999' || right(d, 3) in regexp_replace(x::text, '[ -]', '', 'g')) $f$;
  create function pg_temp.rw_text(e text, net text) returns jsonb language plpgsql as $f$
  declare g public.text_log; k text := substr(md5(random()::text), 1, 12);   -- (the log never keeps the code itself, so the newest text gets one the check knows)
  begin
    select * into g from public.text_log where to_norm = e and ref_kind = 'report_texts' and code_hash is not null order by created_at desc, id limit 1;
    if g.status = 'queued' then perform public.text_log_result(g.id, 'rw-' || g.id, null); end if;
    update public.text_log set code_hash = encode(extensions.digest(k, 'sha256'), 'hex') where id = g.id;
    return public.report_public_text_open(k, net);
  end $f$;
  create function pg_temp.rw_tim(p_lead uuid) returns jsonb language plpgsql as $f$
  declare x jsonb;
  begin
    perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
    x := public.agent_report_signups(p_lead); perform set_config('request.jwt.claims', '', true); return x;
  end $f$;
  create function pg_temp.rw_page(p_contact uuid) returns jsonb language plpgsql as $f$
  declare x jsonb;
  begin
    perform set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
    x := public.agent_person_signups(p_contact); perform set_config('request.jwt.claims', '', true); return x;
  end $f$;
  create function pg_temp.rw_end(ln text) returns text language sql as $f$
    with p as (select * from public.crm_contacts where last_name = ln and archived_at is null), g as (select * from public.leads where contact_id in (select id from p)), t as (select * from public.crm_tasks where lead_id in (select id from g) and done_at is null)
    select (select count(*) from p) || ' person, ' || (select count(*) from g) || ' lead, ' || coalesce((select sum(jsonb_array_length(pg_temp.rw_tim(id))) from g), 0) || ' listed, ' || (select count(*) from t) || ' step, '
      || ((select count(*) from g where coalesce(notes, '') || said ~* 'not confirmed|(?<!confirmed since: )another phone gave|may be the email') + (select count(*) from t where title ~* 'not confirmed|another phone')
        + (select count(*) from public.person_links where contact_id in (select id from p) and doubt is not null) + (select count(*) from g, jsonb_array_elements(pg_temp.rw_tim(g.id)) e where e->>'email_typed' is not null or e->>'another' = 'true')) || ' marked' $f$;

  if coalesce((pg_temp.rw_shows('{"rows": [["ab970812"]], "texts": {"mobile": "029 9999 9708"}}', '9708') > 0 and pg_temp.rw_shows('{"m": "ends 9708"}', '9708') > 0 and pg_temp.rw_shows('{"rows": [["+64 29 9999 9708"]]}', '9708') > 0
    and pg_temp.rw_shows('{"rows": [["ab970812"]], "texts": {"mobile": null}}', '9708') = 0), false) then out := out || 'the check for a mobile showing: finds one, and is not fooled by a sale''s id; '; good := good + 1; else bad := bad + 1; out := out || 'THE CHECK FOR A MOBILE SHOWING: FINDS ONE, AND IS NOT FOOLED BY A SALE''S ID IS WRONG; '; end if;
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
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwfirst', 'email', 'RW-new@example.com', 'stamp', stamp, 'tag', 'print-letters', 'via', 'print'), 'rw-net-1');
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


  -- ══ THE ORDINARY JOURNEYS ══
  -- 1. sign up on a phone, open the link on it
  j := pg_temp.rw_in('Rwone', 'rw-one@example.com', 'rw-net-10'); tk := j->>'phone'; mt := j->>'token';
  perform public.report_public_more(tk, 'rw-net-10', '{"timing": "soon"}'); perform public.report_public_texts(tk, 'rw-net-10', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9701"}');
  j := public.report_public_report_kept(mt, 'rw-net-10', tk);
  if coalesce((j->>'mine' = 'true' and j->'more'->>'email' = 'true' and j->'more'->>'timing' = 'soon' and j->'texts'->>'mobile' = '029 9999 9701' and not (j ? 'mail')), false) then out := out || 'journey 1: the link opened on the phone: confirmed, with its answers and number; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 1: THE LINK OPENED ON THE PHONE: CONFIRMED, WITH ITS ANSWERS AND NUMBER IS WRONG; '; end if;
  j := pg_temp.rw_text('+642999999701', 'rw-net-10'); j := public.report_public_more(tk, 'rw-net-10', '{"address": "1 Rwone Street, Rwvale", "own": "here", "away": "no", "call": true, "consent": true}');
  if coalesce((j->'more'->>'consent' = 'true' and j->>'call_new' = 'true' and j->'person'->>'email' = 'rw-one@example.com' and j->'person'->>'phone' = 'false'), false) then out := out || 'journey 1: and may do everything from then on; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 1: AND MAY DO EVERYTHING FROM THEN ON IS WRONG; '; end if;
  if coalesce((pg_temp.rw_end('Rwone') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select said not like '%(from the phone%' and kind = 'seller' from public.leads x where x.contact_id = (select contact_id from public.report_signups where email = 'rw-one@example.com'))), false) then out := out || 'journey 1: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 1: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;

  -- 2. sign up on a phone, open the link on a laptop, then give everything on the phone, then look on the laptop
  j := pg_temp.rw_in('Rwtwo', 'rw-two@example.com', 'rw-net-11'); tk := j->>'phone'; mt := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-11');
  j := public.report_public_report(mt, 'rw-net-12'); if coalesce((j->>'ok' = 'true' and j->'more'->>'email' = 'true' and not (j ? 'mail')), false) then out := out || 'journey 2: opened on the laptop; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: OPENED ON THE LAPTOP IS WRONG; '; end if;
  if coalesce((public.report_public_report(tk, 'rw-net-11') = j2), false) then out := out || 'journey 2: the phone''s report is the same, to the byte; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: THE PHONE''S REPORT IS THE SAME, TO THE BYTE IS WRONG; '; end if;
  j := public.report_public_more(tk, 'rw-net-11', '{"address": "2 Rwtwo Street, Rwvale", "timing": "year", "own": "here", "own_in": "Rwvale", "away": "yes"}'); j := public.report_public_texts(tk, 'rw-net-11', '{"suburbs": ["Rwvale", "Rwhill"], "mobile": "029 9999 9702"}');
  j := pg_temp.rw_text('+642999999702', 'rw-net-11'); if coalesce((j->>'token' = tk and j->'texts'->>'state' = 'on'), false) then out := out || 'journey 2: its text''s link opens on the phone''s code; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: ITS TEXT''S LINK OPENS ON THE PHONE''S CODE IS WRONG; '; end if;
  j := public.report_public_texts(tk, 'rw-net-11', '{"call": true}'); if coalesce((j->>'mobile' = '029 9999 9702' and j->>'checked' = 'true'), false) then out := out || 'journey 2: a call uses the number it checked, not asked again; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: A CALL USES THE NUMBER IT CHECKED, NOT ASKED AGAIN IS WRONG; '; end if;
  j := public.report_public_more(tk, 'rw-net-11', '{"call": true}'); if coalesce((j->>'call_new' = 'true' and j->'person'->>'email' = 'rw-two@example.com' and j->'person'->>'phone' = 'true' and not (j->'person' ? 'repeat') and j->'person'->>'step' = 'true'), false) then out := out || 'journey 2: tim''s email: theirs, asked on the phone that signed up; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: TIM''S EMAIL: THEIRS, ASKED ON THE PHONE THAT SIGNED UP IS WRONG; '; end if;
  select * into s from public.report_signups where email = 'rw-two@example.com'; select * into l from public.leads where id = s.lead_id;
  if coalesce((pg_temp.rw_end('Rwtwo') = '1 person, 1 lead, 1 listed, 1 step, 0 marked'), false) then out := out || 'journey 2: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;
  if coalesce((l.kind = 'seller' and l.said like '%(from the phone that signed up): Owns a home %Their address: 2 Rwtwo Street, Rwvale. Thinking of moving: in 6 to 12 months.%(from the phone that signed up): Asked Tim to call them.%' and exists (select 1 from public.crm_property_links where contact_id = s.contact_id and property_id = l.property_id and role = 'owner')), false) then out := out || 'journey 2: every answer is on the lead, with where it came from; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: EVERY ANSWER IS ON THE LEAD, WITH WHERE IT CAME FROM IS WRONG; '; end if;
  if coalesce(((select count(*) = 2 from public.crm_contact_methods where contact_id = s.contact_id and value_norm in ('rw-two@example.com', '02999999702'))), false) then out := out || 'journey 2: the email and the checked mobile are on their record; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: THE EMAIL AND THE CHECKED MOBILE ARE ON THEIR RECORD IS WRONG; '; end if;
  j := public.report_public_report(mt, 'rw-net-12');
  if coalesce((j->'more' @> '{"address": true, "timing": "year", "call": true, "email": true}' and j->'texts'->>'state' = 'on' and j->'texts'->>'hidden' = 'true' and j->'texts'->'suburbs' = '["Rwvale", "Rwhill"]'::jsonb), false) then out := out || 'journey 2: the laptop knows all of it is given; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: THE LAPTOP KNOWS ALL OF IT IS GIVEN IS WRONG; '; end if;
  if coalesce((pg_temp.rw_shows(j, '9702') = 0 and position('2 Rwtwo Street' in j::text) = 0), false) then out := out || 'journey 2: and shows neither the mobile nor the address; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: AND SHOWS NEITHER THE MOBILE NOR THE ADDRESS IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-11'); if coalesce((j->'more' @> '{"address": true, "timing": "year", "call": true, "email": false}' and j->'texts'->>'mobile' = '029 9999 9702' and j->'mail'->>'to' = 'rw-two@example.com'), false) then out := out || 'journey 2: the phone has its own, and is not told the link was opened; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 2: THE PHONE HAS ITS OWN, AND IS NOT TOLD THE LINK WAS OPENED IS WRONG; '; end if;

  -- 3. the same, but given on the laptop; then the link is opened on the phone
  j := pg_temp.rw_in('Rwthree', 'rw-three@example.com', 'rw-net-13'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-13', '{"timing": "soon"}'); j2 := public.report_public_report(tk, 'rw-net-13');
  perform public.report_public_report(mt, 'rw-net-14'); j := public.report_public_more(mt, 'rw-net-14', '{"address": "3 Rwthree Street, Rwvale", "timing": "watching", "own": "here", "away": "yes", "call": true, "consent": true}'); if coalesce((j->>'call_new' = 'true' and j->'person'->>'phone' = 'false'), false) then out := out || 'journey 3: given on the laptop; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: GIVEN ON THE LAPTOP IS WRONG; '; end if;
  j := public.report_public_texts(mt, 'rw-net-14', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9703"}'); if coalesce((j->'texts'->>'mobile' = '029 9999 9703' and j->'send'->>'to' = '+642999999703'), false) then out := out || 'journey 3: with a mobile; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: WITH A MOBILE IS WRONG; '; end if;
  j := pg_temp.rw_text('+642999999703', 'rw-net-14'); if coalesce((j->>'token' = mt and j->'texts'->>'state' = 'on'), false) then out := out || 'journey 3: its text''s link opens on the laptop''s code; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: ITS TEXT''S LINK OPENS ON THE LAPTOP''S CODE IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-13'); if coalesce((j = j2), false) then out := out || 'journey 3: the phone''s report is the same, to the byte: its own earlier answer still, and nothing of the laptop''s; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: THE PHONE''S REPORT IS THE SAME, TO THE BYTE: ITS OWN EARLIER ANSWER STILL, AND NOTHING OF THE LAPTOP''S IS WRONG; '; end if;
  j := public.report_public_report_kept(mt, 'rw-net-13', tk);
  if coalesce((j->>'mine' = 'true' and j->'more' @> '{"address": true, "timing": "watching", "call": true, "consent": true, "email": true}' and j->'texts'->>'mobile' = '029 9999 9703' and j->'texts'->>'state' = 'on' and not (j ? 'mail')), false) then out := out || 'journey 3: the link opened on the phone: it sees it all; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: THE LINK OPENED ON THE PHONE: IT SEES IT ALL IS WRONG; '; end if;
  j := public.report_public_report(tk, 'rw-net-13'); if coalesce((j->'more'->>'timing' = 'watching' and j->'texts'->>'mobile' = '029 9999 9703' and not (j ? 'mail')), false) then out := out || 'journey 3: from then on, on its own code too; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: FROM THEN ON, ON ITS OWN CODE TOO IS WRONG; '; end if;
  if coalesce((pg_temp.rw_end('Rwthree') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select kind = 'seller' and said not like '%(from the phone%' from public.leads where id = (select lead_id from public.report_signups where email = 'rw-three@example.com'))), false) then out := out || 'journey 3: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 3: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;

  -- 4. sign up on one phone, later on another with the same email; answers there, and the link opened there
  j := pg_temp.rw_in('Rwfour', 'rw-four@example.com', 'rw-net-15'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-15', '{"timing": "soon"}'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j := pg_temp.rw_in('Rwfour', 'rw-four@example.com', 'rw-net-16'); tk2 := j->>'phone'; if coalesce((j->>'token' = mt and (select repeat_of = s.id from public.report_signups where id = (j->>'id')::uuid)), false) then out := out || 'journey 4: the second phone gets the same link by email; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THE SECOND PHONE GETS THE SAME LINK BY EMAIL IS WRONG; '; end if;
  j2 := public.report_public_more(tk2, 'rw-net-16', '{"address": "4 Rwfour Street, Rwvale", "timing": "year", "own": "elsewhere", "away": "no", "call": true}'); if coalesce((j2->>'call_new' = 'true' and j2->'person'->>'repeat' = 'step'), false) then out := out || 'journey 4: its call is emailed to tim; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: ITS CALL IS EMAILED TO TIM IS WRONG; '; end if;
  perform public.report_public_mailed((j->>'id')::uuid, 'call', null);
  perform public.report_public_texts(tk2, 'rw-net-16', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9704"}'); perform pg_temp.rw_text('+642999999704', 'rw-net-16');
  j2 := pg_temp.rw_tim(s.lead_id); if coalesce((jsonb_array_length(j2) = 2 and j2->1->>'another' = 'true' and j2->1->>'same' = 'false' and j2->1->'texts'->>'mobile' = '029 9999 9704' and (select title like '%not confirmed%' from public.crm_tasks where lead_id = s.lead_id and done_at is null)), false) then out := out || 'journey 4: until then tim sees another phone, not confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: UNTIL THEN TIM SEES ANOTHER PHONE, NOT CONFIRMED IS WRONG; '; end if;
  j3 := public.report_public_report_kept(mt, 'rw-net-16', tk2);
  if coalesce((j3->'more' @> '{"address": true, "timing": "soon", "call": true, "email": true}' and j3->'texts'->>'state' = 'on' and j3->'texts'->'suburbs' = '["Rwhill"]'::jsonb and not (j3 ? 'mail')), false) then out := out || 'journey 4: the link opened there: everything is on their report, and what was answered first stands; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THE LINK OPENED THERE: EVERYTHING IS ON THEIR REPORT, AND WHAT WAS ANSWERED FIRST STANDS IS WRONG; '; end if;
  if coalesce((pg_temp.rw_end('Rwfour') = '1 person, 1 lead, 1 listed, 1 step, 0 marked'), false) then out := out || 'journey 4: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;
  select * into s from public.report_signups where id = s.id; select * into l from public.leads where id = s.lead_id;
  if coalesce((s.call_mailed_at is not null and l.kind = 'seller' and l.said like '%Their address: 4 Rwfour Street, Rwvale.%Asked Tim to call them.%' and s.own_home = 'elsewhere' and (select title in ('Call Rwtest', 'Call them: they asked from the sales report') and due_at <= now() from public.crm_tasks where lead_id = l.id and done_at is null) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = '02999999704')), false) then out := out || 'journey 4: the answers, the step, the number, and no second email about the call; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THE ANSWERS, THE STEP, THE NUMBER, AND NO SECOND EMAIL ABOUT THE CALL IS WRONG; '; end if;
  j3 := public.report_public_more(tk2, 'rw-net-16', '{"call": true}'); if coalesce((j3->>'ok' = 'true' and not (j3 ? 'call_new')), false) then out := out || 'journey 4: the call is not asked for twice; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THE CALL IS NOT ASKED FOR TWICE IS WRONG; '; end if;
  j3 := public.report_public_report(tk2, 'rw-net-16'); j2 := public.report_public_report(mt, 'rw-net-16b'); if coalesce((j3->'more' = j2->'more' and j3->'texts'->>'state' = 'on'), false) then out := out || 'journey 4: that phone and the link show the same from then on; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THAT PHONE AND THE LINK SHOW THE SAME FROM THEN ON IS WRONG; '; end if;
  if coalesce((public.report_public_report(tk, 'rw-net-15')->'texts'->>'state' = 'none' and public.report_public_report(tk, 'rw-net-15')->'more'->>'address' = 'false' and public.report_public_report_kept(mt, 'rw-net-15', tk)->'more'->>'address' = 'true'), false) then out := out || 'journey 4: the first phone sees it once it opens the link too; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 4: THE FIRST PHONE SEES IT ONCE IT OPENS THE LINK TOO IS WRONG; '; end if;

  -- 5. a call with a mobile nobody checked: 31 and 90 days later the number is still there for Tim
  delete from public.offer_hits where kind like 'report%'; j := pg_temp.rw_in('Rwfive', 'rw-five@example.com', 'rw-net-17'); tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid;
  j := pg_temp.rw_in('Rwfive', 'rw-five@example.com', 'rw-net-18'); tk2 := j->>'phone';
  perform public.report_public_texts(tk, 'rw-net-17', '{"call": true, "mobile": "029 9999 9705"}'); perform public.report_public_more(tk, 'rw-net-17', '{"call": true}'); perform public.report_public_texts(tk2, 'rw-net-18', '{"call": true, "mobile": "029 9999 9706"}'); perform public.report_public_more(tk2, 'rw-net-18', '{"call": true}');
  for n in 1 .. 2 loop
    update public.report_signups set created_at = created_at - interval '45 days', opened_at = opened_at - interval '45 days', last_opened_at = last_opened_at - interval '45 days', instant_at = instant_at - interval '45 days', email_asked_at = email_asked_at - interval '45 days', last_sent_at = last_sent_at - interval '45 days', more_at = more_at - interval '45 days' where last_name = 'Rwfive';
    perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false); perform public.report_texts_run();
    j := pg_temp.rw_tim(s.lead_id); if coalesce((j->0->'texts'->'call'->>'mobile' = '029 9999 9705' and j->1->'texts'->'call'->>'mobile' = '029 9999 9706' and j->1->>'another' = 'true'), false) then out := out || 'journey 5: weeks later, both numbers are still there for tim; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 5: WEEKS LATER, BOTH NUMBERS ARE STILL THERE FOR TIM IS WRONG; '; end if;
    if coalesce((public.report_public_report(tk, 'rw-net-17')->>'ok' = 'true' and public.report_public_report(tk2, 'rw-net-18')->>'ok' = 'true'), false) then out := out || 'journey 5: and both phones'' codes still open the report; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 5: AND BOTH PHONES'' CODES STILL OPEN THE REPORT IS WRONG; '; end if;
  end loop;
  update public.report_signups set created_at = created_at - interval '40 days' where last_name = 'Rwfive';

  -- 6. a typing slip: the form again with the right email, then confirmed
  delete from public.offer_hits where kind like 'report%'; j := pg_temp.rw_in('Rwsix', 'rw-sixx@example.com', 'rw-net-19'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_more(tk, 'rw-net-19', '{"timing": "soon", "call": true}'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j2 := pg_temp.rw_form2(tk, 'Rwsix', 'RW-six@example.com', 'rw-net-19'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; j3 := public.report_public_report(j2->>'phone', 'rw-net-19');
  if coalesce((j2->>'phone' <> tk and j2->>'send' = 'true' and s2.id <> s.id and s2.lead_id <> s.lead_id and s2.email_ask = 'rw-six@example.com' and j3->'more' @> '{"timing": null, "call": false, "address": false}' and j3->'mail'->>'to' = 'rw-six@example.com'), false) then out := out || 'journey 6: a sign-up and code of its own, and a fresh report; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 6: A SIGN-UP AND CODE OF ITS OWN, AND A FRESH REPORT IS WRONG; '; end if;
  j3 := public.report_public_report_kept(j2->>'token', 'rw-net-19', j2->>'phone');
  if coalesce((j3->'more'->>'email' = 'true' and (select email = 'rw-six@example.com' from public.report_signups where id = s2.id) and (select email is null and email_ask = 'rw-sixx@example.com' and timing = 'soon' and call_asked_at is not null and lead_id = s.lead_id from public.report_signups where id = s.id)), false) then out := out || 'journey 6: the new link confirms the new one; the old one is as it was, its call still waiting; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 6: THE NEW LINK CONFIRMS THE NEW ONE; THE OLD ONE IS AS IT WAS, ITS CALL STILL WAITING IS WRONG; '; end if;
  if coalesce(((select notes like '%: the phone that gave the email rw-sixx@example.com as Rwtest Rwsix has since given another email, rw-six@example.com.' from public.leads where id = s.lead_id) and (select doubt is not null and doubt_contact_id = s.contact_id from public.person_links where source = 'lead' and source_id = s2.lead_id)), false) then out := out || 'journey 6: tim is told on the old lead, and asked: same person?; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 6: TIM IS TOLD ON THE OLD LEAD, AND ASKED: SAME PERSON? IS WRONG; '; end if;

  -- 7. the form sent twice, because the first answer was lost: the page only has the second code
  j2 := pg_temp.rw_in('Rwseven', 'rw-seven@example.com', 'rw-net-21'); j := pg_temp.rw_in('Rwseven', 'rw-seven@example.com', 'rw-net-21'); tk := j->>'phone'; if coalesce((j->>'ok' = 'true' and j->>'token' = j2->>'token'), false) then out := out || 'journey 7: one link, sent twice; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 7: ONE LINK, SENT TWICE IS WRONG; '; end if;
  perform public.report_public_more(tk, 'rw-net-21', '{"address": "7 Rwseven Street, Rwvale", "timing": "year", "own": "here", "away": "no", "call": true}'); perform public.report_public_texts(tk, 'rw-net-21', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9707"}'); perform pg_temp.rw_text('+642999999707', 'rw-net-21');
  j := public.report_public_report_kept(j->>'token', 'rw-net-21', tk); if coalesce((j->'more' @> '{"address": true, "timing": "year", "call": true, "email": true}' and j->'texts'->>'state' = 'on'), false) then out := out || 'journey 7: the link opened: everything is there; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 7: THE LINK OPENED: EVERYTHING IS THERE IS WRONG; '; end if;
  if coalesce((pg_temp.rw_end('Rwseven') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select title = 'Call them: they asked from the sales report' or title = 'Call Rwtest' from public.crm_tasks where lead_id = (select lead_id from public.report_signups where email = 'rw-seven@example.com') and done_at is null) and exists (select 1 from public.crm_contact_methods where value_norm = '02999999707')), false) then out := out || 'journey 7: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 7: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;

  -- 8. a reader from before (068, one code only) types their email on a new phone and opens the link there
  insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash) select x, public.report_token_hash(public.report_token(x)), 'Rwtest', 'Rweight', 'rw-eight@example.com', '029 9999 9708', '02999999708', 'online', repeat('b', 64) from (select gen_random_uuid() x) y returning * into s;
  mt := public.report_token(s.id); j := public.report_public_report(mt, 'rw-net-22'); select * into s from public.report_signups where id = s.id; if coalesce((jsonb_array_length(j->'rows') > 0 and not (j ? 'mail') and j->'more'->>'email' = 'true' and j->'texts'->>'mobile' = '029 9999 9708' and s.lead_id is not null and s.instant_at is null), false) then out := out || 'journey 8: their old link opens as it did; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 8: THEIR OLD LINK OPENS AS IT DID IS WRONG; '; end if;
  j := pg_temp.rw_in('Rweight', 'rw-eight@example.com', 'rw-net-23'); tk := j->>'phone'; if coalesce((j->>'token' = mt and tk <> mt and pg_temp.rw_shows(public.report_public_report(tk, 'rw-net-23'), '9708') = 0), false) then out := out || 'journey 8: their own link by email, and nothing of theirs on the new phone; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 8: THEIR OWN LINK BY EMAIL, AND NOTHING OF THEIRS ON THE NEW PHONE IS WRONG; '; end if;
  perform public.report_public_more(tk, 'rw-net-23', '{"timing": "soon", "address": "8 Rweight Street, Rwvale"}'); j := public.report_public_report_kept(mt, 'rw-net-23', tk);
  if coalesce((j->'more' @> '{"address": true, "timing": "soon", "email": true}' and j->'texts'->>'mobile' = '029 9999 9708' and public.report_public_report(tk, 'rw-net-23')->'more'->>'timing' = 'soon'), false) then out := out || 'journey 8: opened there: the old report, with the new answers; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 8: OPENED THERE: THE OLD REPORT, WITH THE NEW ANSWERS IS WRONG; '; end if;
  perform public.report_public_more(mt, 'rw-net-23', '{"consent": true}'); if coalesce((pg_temp.rw_end('Rweight') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select consent and phone_says is null from public.report_signups where id = s.id)), false) then out := out || 'journey 8: one person, one lead, nothing marked, and a yes counts; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 8: ONE PERSON, ONE LEAD, NOTHING MARKED, AND A YES COUNTS IS WRONG; '; end if;

  -- 9. a sale text reader gives their email
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwnine', 'mobile', '029 9999 9709', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-24');
  j := pg_temp.rw_text('+642999999709', 'rw-net-24'); tk := j->>'token'; if coalesce((j->>'open' = 'false' and public.report_public_report(tk, 'rw-net-24')->>'limited' = 'true'), false) then out := out || 'journey 9: behind the wall until an email is given; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 9: BEHIND THE WALL UNTIL AN EMAIL IS GIVEN IS WRONG; '; end if;
  j := public.report_public_text_email(tk, 'rw-net-24', 'rw-nine@example.com'); mt := j->>'token'; j2 := public.report_public_report(tk, 'rw-net-24');
  if coalesce((j->>'phone' = tk and j->>'now' = 'true' and jsonb_array_length(j2->'rows') > 0 and j2->'mail'->>'to' = 'rw-nine@example.com' and j2->'texts'->>'state' = 'on'), false) then out := out || 'journey 9: given: the whole report, at once; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 9: GIVEN: THE WHOLE REPORT, AT ONCE IS WRONG; '; end if;
  perform public.report_public_more(tk, 'rw-net-24', '{"timing": "year"}'); update public.report_signups set email_asked_at = now() - interval '40 days' where last_name = 'Rwnine'; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  j := public.report_public_report_kept(mt, 'rw-net-24', tk); if coalesce((j->>'mine' = 'true' and j->'more' @> '{"timing": "year", "email": true}' and j->'texts'->>'mobile' = '029 9999 9709'), false) then out := out || 'journey 9: its link does not stop after 30 days, and confirms the email; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 9: ITS LINK DOES NOT STOP AFTER 30 DAYS, AND CONFIRMS THE EMAIL IS WRONG; '; end if;
  if coalesce((pg_temp.rw_end('Rwnine') = '1 person, 1 lead, 1 listed, 1 step, 0 marked' and (select count(*) = 2 from public.crm_contact_methods where value_norm in ('rw-nine@example.com', '02999999709'))), false) then out := out || 'journey 9: one person, one lead, nothing marked; '; good := good + 1; else bad := bad + 1; out := out || 'JOURNEY 9: ONE PERSON, ONE LEAD, NOTHING MARKED IS WRONG; '; end if;

  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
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


  -- ══ THE UNFRIENDLY ONES ══
  -- A. someone types another person's email. The same steps on three phones: an email nobody has opened, one its owner has opened (and given things
  -- through), and one a stranger already had. Every answer must be the same, today and 31 days on
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_steps(em text, tk text, mob text, late boolean) returns text language plpgsql as $f$
  declare a jsonb := '[]'; x jsonb; net text := 'rw-steps-' || em || late;
  begin
    x := public.report_public_report(tk, net); a := a || jsonb_build_array(x - 'rows' - 'look');
    if late then x := public.report_public_text_email(tk, net, em); return replace(replace(replace((a || jsonb_build_array(x - 'id' - 'token' - 'first_name'))::text, em, 'EMAIL'), tk, 'CODE'), mob, 'MOBILE'); end if;
    foreach x in array array['{"timing": "soon"}', '{"address": "9 Rwtyped Road, Rwvale", "own": "no", "away": "no"}', '{"call": true}', '{"call": true}', '{"consent": true}']::jsonb[] loop
      x := public.report_public_more(tk, net, x); a := a || jsonb_build_array(x - 'id' - 'lead_id' - 'person'); end loop;   -- (the door keeps these to itself)
    foreach x in array array[jsonb_build_object('call', true), jsonb_build_object('call', true, 'mobile', mob), jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob), '{"stop": true}', jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob)] loop
      update public.text_log set created_at = created_at - interval '2 days' where to_norm = public.report_text_e164(mob);   -- (one first text a number a day)
      x := public.report_public_texts(tk, net, x); a := a || jsonb_build_array(x - 'send' || jsonb_build_object('sent', x->'send' <> 'null'::jsonb)); end loop;
    x := public.report_public_text_email(tk, net, em); a := a || jsonb_build_array(x - 'id' - 'token' - 'first_name'); x := public.report_public_report(tk, net); a := a || jsonb_build_array(x - 'rows' - 'look');
    return replace(replace(replace(a::text, em, 'EMAIL'), tk, 'CODE'), mob, 'MOBILE');
  end $f$;
  j := pg_temp.rw_in('Rwtypa', 'rw-qa@example.com', 'rw-net-30'); j2 := pg_temp.rw_in('Rwtypb', 'rw-qb@example.com', 'rw-net-31'); perform pg_temp.rw_in('Rwowner', 'rw-qc@example.com', 'rw-net-32', 'Rwqueen'); j3 := pg_temp.rw_in('Rwtypc', 'rw-qc@example.com', 'rw-net-33');
  ph := array[j->>'phone', j2->>'phone', j3->>'phone']; mt := j2->>'token'; select * into s from public.report_signups where last_name = 'Rwtypb'; select * into s2 from public.report_signups where last_name = 'Rwowner';
  if coalesce(((select string_agg(k, ',' order by k) from jsonb_object_keys(j) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j3) k) and j - array['id', 'phone', 'token', 'email', 'first_name'] = j3 - array['id', 'phone', 'token', 'email', 'first_name']), false) then out := out || 'a new email and a known one: the form''s answer is the same; '; good := good + 1; else bad := bad + 1; out := out || 'A NEW EMAIL AND A KNOWN ONE: THE FORM''S ANSWER IS THE SAME IS WRONG; '; end if;
  perform public.report_public_report(mt, 'rw-net-34'); perform public.report_public_report(j3->>'token', 'rw-net-35');   -- both owners open their links, and give things
  perform public.report_public_more(mt, 'rw-net-34', '{"timing": "watching", "address": "5 Rwhome Street, Rwvale", "own": "here", "away": "yes", "call": true, "consent": true}'); perform public.report_public_texts(mt, 'rw-net-34', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9730"}'); perform pg_temp.rw_text('+642999999730', 'rw-net-34'); perform public.report_public_report(j3->>'token', 'rw-net-35');
  tr := array[pg_temp.rw_steps('rw-qa@example.com', ph[1], '029 9999 9731', false), pg_temp.rw_steps('rw-qb@example.com', ph[2], '029 9999 9732', false), pg_temp.rw_steps('rw-qc@example.com', ph[3], '029 9999 9733', false)];
  if coalesce((length(tr[1]) > 3000 and tr[1] = tr[2]), false) then out := out || 'never opened, and opened by its owner: every answer to the typist is the same, to the byte; '; good := good + 1; else bad := bad + 1; out := out || 'NEVER OPENED, AND OPENED BY ITS OWNER: EVERY ANSWER TO THE TYPIST IS THE SAME, TO THE BYTE IS WRONG; '; end if;
  if coalesce((tr[1] = tr[3]), false) then out := out || 'a sign-up of its own, and another phone of a known one: the same too; '; good := good + 1; else bad := bad + 1; out := out || 'A SIGN-UP OF ITS OWN, AND ANOTHER PHONE OF A KNOWN ONE: THE SAME TOO IS WRONG; '; end if;
  if tr[1] <> tr[2] or tr[1] <> tr[3] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n[C] ' || tr[3] || E'\n'; end if;
  j := public.report_public_report(mt, 'rw-net-34'); if coalesce((pg_temp.rw_shows(j, '9732') = 0 and position('Rwtyped' in j::text) = 0 and position('9730' in tr[2]) = 0 and position('Rwhome' in tr[2]) = 0), false) then out := out || 'neither sees the other''s mobile or address; '; good := good + 1; else bad := bad + 1; out := out || 'NEITHER SEES THE OTHER''S MOBILE OR ADDRESS IS WRONG; '; end if;
  if coalesce(((select status = 'checked' and by_mail from public.report_texts where signup_id = s.id and mobile_e164 = '+642999999730') and exists (select 1 from public.report_signups x join public.report_texts y on y.signup_id = x.id where x.repeat_of = s.id and y.mobile_e164 = '+642999999732') and j->'texts'->>'state' = 'on' and j->'texts'->>'mobile' = '029 9999 9730'), false) then out := out || 'the phone''s number is kept beside the owner''s, whose texts go on; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE''S NUMBER IS KEPT BESIDE THE OWNER''S, WHOSE TEXTS GO ON IS WRONG; '; end if;
  if coalesce(((select e->>'another' = 'true' and e->'texts'->>'mobile' = '029 9999 9732' from jsonb_array_elements(pg_temp.rw_tim(s.lead_id)) with ordinality x(e, o) where o = 2) and jsonb_array_length(pg_temp.rw_tim(s.lead_id)) = 2), false) then out := out || 'and tim sees both; '; good := good + 1; else bad := bad + 1; out := out || 'AND TIM SEES BOTH IS WRONG; '; end if;
  select * into l from public.leads where id = s2.lead_id; j := pg_temp.rw_tim(s2.lead_id);
  if coalesce((l.said !~ 'Rwtyped|973' and l.kind = 'buyer' and (select address = '' and timing is null and call_asked_at is null from public.report_signups where id = s2.id) and not exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm like '%973%')), false) then out := out || 'another phone''s answers change nothing of the confirmed person''s; '; good := good + 1; else bad := bad + 1; out := out || 'ANOTHER PHONE''S ANSWERS CHANGE NOTHING OF THE CONFIRMED PERSON''S IS WRONG; '; end if;
  if coalesce((l.notes like 'Sales report, % not confirmed: another phone gave the email rw-qc@example.com as Rwtest Rwtypc.%It is thinking of moving in the next 6 months.%It gave the address 9 Rwtyped Road, Rwvale, doesn''t own a home in Dunedin%asked Tim to call them.%' and j->1->>'another' = 'true' and j->1->>'address' = '9 Rwtyped Road, Rwvale' and j->1->'texts'->>'mobile' = '029 9999 9733'), false) then out := out || 'tim sees them, dated and not confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'TIM SEES THEM, DATED AND NOT CONFIRMED IS WRONG; '; end if;
  if coalesce(((select title like '%, not confirmed: Rwtest Rwtypc' and due_at <= now() from public.crm_tasks where lead_id = s2.lead_id and done_at is null)), false) then out := out || 'and a step due for the call; '; good := good + 1; else bad := bad + 1; out := out || 'AND A STEP DUE FOR THE CALL IS WRONG; '; end if;
  update public.report_signups set created_at = created_at - interval '31 days', instant_at = instant_at - interval '31 days', opened_at = opened_at - interval '31 days', last_opened_at = last_opened_at - interval '31 days', email_asked_at = email_asked_at - interval '31 days', email_proven_at = email_proven_at - interval '31 days', last_sent_at = last_sent_at - interval '31 days' where last_name in ('Rwtypa', 'Rwtypb', 'Rwtypc', 'Rwowner');
  delete from public.offer_hits where kind like 'report%'; perform public.report_signup_guard(public.offer_net('rw-net-x'), null, stamp, false);
  tr := array[pg_temp.rw_steps('rw-qa@example.com', ph[1], '029 9999 9731', true), pg_temp.rw_steps('rw-qb@example.com', ph[2], '029 9999 9732', true), pg_temp.rw_steps('rw-qc@example.com', ph[3], '029 9999 9733', true)];
  if coalesce((tr[1] like '%"ok": true%' and tr[1] = tr[2] and tr[1] = tr[3]), false) then out := out || '31 days on: all three still open, and answer the same; '; good := good + 1; else bad := bad + 1; out := out || '31 DAYS ON: ALL THREE STILL OPEN, AND ANSWER THE SAME IS WRONG; '; end if;
  for n in 1 .. 3 loop j := public.report_public_text_email(ph[1], 'rw-net-36', 'rw-qa@example.com'); j2 := public.report_public_text_email(ph[2], 'rw-net-37', 'rw-qb@example.com'); end loop; if coalesce((j->>'reason' = 'too_many_emails' and j = j2), false) then out := out || 'three emails a day from one phone, whoever has opened them; '; good := good + 1; else bad := bad + 1; out := out || 'THREE EMAILS A DAY FROM ONE PHONE, WHOEVER HAS OPENED THEM IS WRONG; '; end if;
  j := public.report_public_more(ph[2], 'rw-net-37', '{"consent": true}'); if coalesce((j->'more'->>'consent' = 'false'), false) then out := out || 'the typist can''t say yes to the market update for them; '; good := good + 1; else bad := bad + 1; out := out || 'THE TYPIST CAN''T SAY YES TO THE MARKET UPDATE FOR THEM IS WRONG; '; end if;
  j := public.report_public_report_kept(ph[2], 'rw-net-37', ph[2]); if coalesce((not (j ? 'mine') and (select phone_says is not null from public.report_signups where id = s.id)), false) then out := out || 'its own code alone proves nothing; '; good := good + 1; else bad := bad + 1; out := out || 'ITS OWN CODE ALONE PROVES NOTHING IS WRONG; '; end if;
  -- the owner's stop does not reach the typist's page, and the typist can't stop a number given through the link
  j := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-38'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_report(mt, 'rw-net-39'); perform public.report_public_texts(mt, 'rw-net-39', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9734"}');
  j2 := public.report_public_texts(tk, 'rw-net-38', '{"stop": true}'); j3 := public.report_public_texts(tk, 'rw-net-38', '{"call": true}');
  if coalesce((j2->'texts'->>'state' = 'none' and j3->'mobile' = 'null'::jsonb and pg_temp.rw_shows(j2 - 'id', '9734') = 0 and pg_temp.rw_shows(j3 - 'id', '9734') = 0 and (select status = 'waiting' and by_mail from public.report_texts where mobile_e164 = '+642999999734')), false) then out := out || 'the phone can neither stop nor learn a number given through the link; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE CAN NEITHER STOP NOR LEARN A NUMBER GIVEN THROUGH THE LINK IS WRONG; '; end if;

  delete from public.offer_hits where kind like 'report%';
  -- B. a lead Tim has closed: whoever gives the email next is new. First, one never confirmed
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwshut', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-40'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  j3 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwafter', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-41');
  perform set_config('request.jwt.claims', agent, true); perform public.agent_lead_close(s.lead_id, 'not_selling', ''); perform set_config('request.jwt.claims', '', true);
  if coalesce(((select status = 'closed' from public.leads where id = s.lead_id) and (public.report_signup_known('rw-shut@example.com')).id is null), false) then out := out || 'closed by tim: its email is not a known one; '; good := good + 1; else bad := bad + 1; out := out || 'CLOSED BY TIM: ITS EMAIL IS NOT A KNOWN ONE IS WRONG; '; end if;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwowner', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-42'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l2 from public.leads where id = s2.lead_id;
  if coalesce((s2.repeat_of is null and s2.contact_id is not null and s2.contact_id <> s.contact_id and l2.status = 'open' and l2.id <> s.lead_id and j2->>'token' <> j->>'token'), false) then out := out || 'so the owner is new: a sign-up, person, lead and link of their own; '; good := good + 1; else bad := bad + 1; out := out || 'SO THE OWNER IS NEW: A SIGN-UP, PERSON, LEAD AND LINK OF THEIR OWN IS WRONG; '; end if;
  if coalesce(((public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwthird', 'email', 'rw-shut@example.com', 'stamp', stamp), 'rw-net-43')->>'token') = j2->>'token'), false) then out := out || 'and theirs is the one known from then on; '; good := good + 1; else bad := bad + 1; out := out || 'AND THEIRS IS THE ONE KNOWN FROM THEN ON IS WRONG; '; end if;
  j3 := public.report_public_more(j3->>'phone', 'rw-net-41', '{"timing": "soon", "call": true}');
  if coalesce((j3->>'ok' = 'true' and j3->>'call_new' = 'true' and j3->'person'->>'repeat' = 'closed' and j3->'person'->>'step' = 'false' and j3->>'lead_id' = s.lead_id::text and (select repeat_of = s.id and timing = 'soon' and call_asked_at is not null from public.report_signups where last_name = 'Rwafter') and (select notes like '%as Rwtest Rwafter. It is thinking of moving in the next 6 months, asked Tim to call them.%' and status = 'closed' from public.leads where id = s.lead_id) and coalesce((select notes from public.leads where id = l2.id), '') not like '%Rwafter%'), false) then out := out || 'another phone of the closed one: its answers stay on its row, and its call still emails tim, who is told the lead is closed; '; good := good + 1; else bad := bad + 1; out := out || 'ANOTHER PHONE OF THE CLOSED ONE: ITS ANSWERS STAY ON ITS ROW, AND ITS CALL STILL EMAILS TIM, WHO IS TOLD THE LEAD IS CLOSED IS WRONG; '; end if;
  perform public.report_public_report(j2->>'token', 'rw-net-44'); select * into s2 from public.report_signups where id = s2.id; if coalesce((s2.email = 'rw-shut@example.com' and s2.email_proven_at is not null and not s2.tell_tim), false) then out := out || 'they confirm it on their own lead; '; good := good + 1; else bad := bad + 1; out := out || 'THEY CONFIRM IT ON THEIR OWN LEAD IS WRONG; '; end if;
  -- the closed one's own link, opened after all: it works, Tim hears once, and the lead stays closed
  j3 := public.report_public_report(j->>'token', 'rw-net-45'); select * into s from public.report_signups where id = s.id;
  if coalesce((j3->>'ok' = 'true' and jsonb_array_length(j3->'rows') > 0 and j3->>'notice' = 'true' and s.email is null and s.email_proven_at is not null and public.report_signup_email(s) = 'rw-shut@example.com'), false) then out := out || 'the older link still works, with one confirmed address on each; '; good := good + 1; else bad := bad + 1; out := out || 'THE OLDER LINK STILL WORKS, WITH ONE CONFIRMED ADDRESS ON EACH IS WRONG; '; end if;
  if coalesce(((select status = 'closed' and said like '%Confirmed their email: rw-shut@example.com.' from public.leads where id = s.lead_id)), false) then out := out || 'the lead stays closed, and says so; '; good := good + 1; else bad := bad + 1; out := out || 'THE LEAD STAYS CLOSED, AND SAYS SO IS WRONG; '; end if;
  j3 := public.report_public_notice(j->>'token'); if coalesce((jsonb_array_length(j3) = 1 and j3->0->>'id' = s.id::text and j3->0->>'name' = 'Rwtest Rwshut' and j3->0->>'email' = 'rw-shut@example.com' and j3->0->>'lead_id' = s.lead_id::text), false) then out := out || 'tim is told who, and which lead; '; good := good + 1; else bad := bad + 1; out := out || 'TIM IS TOLD WHO, AND WHICH LEAD IS WRONG; '; end if;
  perform public.report_public_mailed(s.id, 'closed', 'no'); if coalesce((jsonb_array_length(public.report_public_notice(j->>'token')) = 1), false) then out := out || 'an email that did not go is tried again; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL THAT DID NOT GO IS TRIED AGAIN IS WRONG; '; end if;
  perform public.report_public_mailed(s.id, 'closed', null); if coalesce((jsonb_array_length(public.report_public_notice(j->>'token')) = 0 and not (public.report_public_report(j->>'token', 'rw-net-45') ? 'notice')), false) then out := out || 'and only once when it did; '; good := good + 1; else bad := bad + 1; out := out || 'AND ONLY ONCE WHEN IT DID IS WRONG; '; end if;
  -- then one confirmed, then closed: two sign-ups with the one email, and the table's own rule on it
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpast', 'email', 'rw-past@example.com', 'stamp', stamp), 'rw-net-46'); perform public.report_public_report(j->>'token', 'rw-net-46'); select * into s from public.report_signups where id = (j->>'id')::uuid;
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = s.lead_id;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpresent', 'email', 'rw-past@example.com', 'stamp', stamp), 'rw-net-47'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid;
  if coalesce((s.email = 'rw-past@example.com' and s2.repeat_of is null and s2.lead_id is not null and s2.lead_id <> s.lead_id), false) then out := out || 'a confirmed one, closed: the same; '; good := good + 1; else bad := bad + 1; out := out || 'A CONFIRMED ONE, CLOSED: THE SAME IS WRONG; '; end if;
  j3 := public.report_public_report(j2->>'token', 'rw-net-48'); select * into s2 from public.report_signups where id = s2.id; select * into pl from public.person_links where source = 'lead' and source_id = s2.lead_id;
  if coalesce((j3->>'ok' = 'true' and s2.email is null and s2.email_proven_at is not null and public.report_signup_email(s2) = 'rw-past@example.com' and j3->'more'->>'email' = 'true' and exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm = 'rw-past@example.com')), false) then out := out || 'both confirmed, though only one row may hold the address; '; good := good + 1; else bad := bad + 1; out := out || 'BOTH CONFIRMED, THOUGH ONLY ONE ROW MAY HOLD THE ADDRESS IS WRONG; '; end if;
  if coalesce((pl.doubt like 'Same email as %' and pl.doubt_contact_id = s.contact_id), false) then out := out || 'and tim is asked: same person?; '; good := good + 1; else bad := bad + 1; out := out || 'AND TIM IS ASKED: SAME PERSON? IS WRONG; '; end if;
  if coalesce((public.report_public_report(j->>'token', 'rw-net-46')->>'ok' = 'true' and (public.report_signup_known('rw-past@example.com')).id = s2.id), false) then out := out || 'the first link goes on working; '; good := good + 1; else bad := bad + 1; out := out || 'THE FIRST LINK GOES ON WORKING IS WRONG; '; end if;
  perform public.report_public_more(j2->>'token', 'rw-net-48', '{"consent": true}'); if coalesce(((select consent from public.report_signups where id = s2.id)), false) then out := out || 'and the second may say yes to the market update; '; good := good + 1; else bad := bad + 1; out := out || 'AND THE SECOND MAY SAY YES TO THE MARKET UPDATE IS WRONG; '; end if;
  update public.leads set became_file_at = now() where id = s2.lead_id; if coalesce(((public.report_signup_known('rw-past@example.com')).id = s2.id), false) then out := out || 'a lead that became a file, still open, counts; '; good := good + 1; else bad := bad + 1; out := out || 'A LEAD THAT BECAME A FILE, STILL OPEN, COUNTS IS WRONG; '; end if;

  -- C. "Use a different email" is the form again, whatever is so of the email it leaves: never opened, opened by its owner, or another phone's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_leave(k text, prep text) returns text language plpgsql as $f$   -- signs up, prepares the old email as asked, leaves it: what the page is told, and the report it then has
  declare a jsonb; c jsonb; w jsonb; em text := 'rw-lv' || k || '@example.com'; net text := 'rw-lv-' || k; nw text := 'rw-lvn' || k || '@example.com';
  begin
    if prep = 'repeat' then perform pg_temp.rw_in('Rwlvfirst' || k, em, net || 'a', 'Rwfirst'); end if;
    a := pg_temp.rw_in('Rwleaver', em, net, 'Rwlv' || k);
    if prep = 'repeated' then perform pg_temp.rw_in('Rwlvnext' || k, em, net || 'b', 'Rwnext'); end if;
    if prep = 'opened' then perform public.report_public_report(a->>'token', net || 'c'); perform public.report_public_more(a->>'token', net || 'c', '{"timing": "watching"}'); end if;
    if prep = 'closed' then update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (a->>'id')::uuid); end if;
    perform public.report_public_more(a->>'phone', net, '{"timing": "soon", "address": "5 Rwleaver Street, Rwvale", "call": true}');
    w := public.report_public_text_email(a->>'phone', net, nw);
    c := pg_temp.rw_form2(a->>'phone', 'Rwleaver', nw, net, 'Rwlv' || k);
    return replace(replace(replace(jsonb_build_array(w, c - 'id' - 'phone' - 'token', c->>'phone' <> a->>'phone', c->>'token' <> a->>'token', public.report_public_report(c->>'phone', net) - 'rows' - 'look', public.report_public_report(a->>'phone', net) - 'rows' - 'look')::text, nw, 'NEW'), em, 'OLD'), 'Rwlv' || k, 'NAME');
  end $f$;
  tr := array[pg_temp.rw_leave('a', ''), pg_temp.rw_leave('b', 'opened'), pg_temp.rw_leave('c', 'repeated'), pg_temp.rw_leave('d', 'repeat'), pg_temp.rw_leave('e', 'closed')];
  if coalesce((tr[1] like '[{"ok": false, "reason": "other_email"}, {"ok": true,%' and tr[1] = tr[2] and tr[1] = tr[3] and tr[1] = tr[4] and tr[1] = tr[5]), false) then out := out || 'leaving an email never opened, opened, given on another phone, someone else''s, or of a closed lead: the same answers and the same fresh screen, to the byte; '; good := good + 1; else bad := bad + 1; out := out || 'LEAVING AN EMAIL NEVER OPENED, OPENED, GIVEN ON ANOTHER PHONE, SOMEONE ELSE''S, OR OF A CLOSED LEAD: THE SAME ANSWERS AND THE SAME FRESH SCREEN, TO THE BYTE IS WRONG; '; end if;
  if tr[1] <> tr[2] or tr[1] <> tr[3] or tr[1] <> tr[4] or tr[1] <> tr[5] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n[C] ' || tr[3] || E'\n[D] ' || tr[4] || E'\n[E] ' || tr[5] || E'\n'; end if;
  select * into s from public.report_signups where email_ask = 'rw-lvb@example.com'; select * into s2 from public.report_signups where email_ask = 'rw-lvnb@example.com';
  if coalesce((s.email = 'rw-lvb@example.com' and s.timing = 'soon' and s2.timing is null and s2.address = '' and s2.call_asked_at is null and s2.mobile is null and s2.lead_id <> s.lead_id), false) then out := out || 'nothing is carried over, and nothing of the owner''s has moved; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING IS CARRIED OVER, AND NOTHING OF THE OWNER''S HAS MOVED IS WRONG; '; end if;
  if coalesce(((select notes like '%: the phone that gave the email rw-lvd@example.com as Rwlvd Rwleaver has since given another email, rw-lvnd@example.com.%' from public.leads where id = (select kn.lead_id from public.report_signups rp join public.report_signups kn on kn.id = rp.repeat_of where rp.email_ask = 'rw-lvd@example.com')) and (select doubt is null from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where email_ask = 'rw-lvnd@example.com'))), false) then out := out || 'someone else''s email, left: the line, and nobody is asked if they are that person; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEONE ELSE''S EMAIL, LEFT: THE LINE, AND NOBODY IS ASKED IF THEY ARE THAT PERSON IS WRONG; '; end if;
  -- the question: against the old person when nothing else is asked yet, and never over one that is
  j := pg_temp.rw_in('Rwann', 'rw-ann1@example.com', 'rw-net-50', 'Rwann'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_form2(j->>'phone', 'Rwannie', 'rw-ann2@example.com', 'rw-net-50', 'Rwanne'); select * into pl from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where id = (j2->>'id')::uuid);
  if coalesce((pl.doubt = 'Same phone as Rwann Rwann, who first gave another email. Check whether they are the same person.' and pl.doubt_contact_id = s.contact_id), false) then out := out || 'another name on the new form: same person?, against the old one; '; good := good + 1; else bad := bad + 1; out := out || 'ANOTHER NAME ON THE NEW FORM: SAME PERSON?, AGAINST THE OLD ONE IS WRONG; '; end if;
  j3 := pg_temp.rw_form2(j2->>'phone', 'Rwclient', 'rw-ann3@example.com', 'rw-net-50'); select * into pl from public.person_links where source = 'lead' and source_id = (select lead_id from public.report_signups where id = (j3->>'id')::uuid); if coalesce((pl.doubt like 'Same name as %'), false) then out := out || 'a question about someone else is not written over; '; good := good + 1; else bad := bad + 1; out := out || 'A QUESTION ABOUT SOMEONE ELSE IS NOT WRITTEN OVER IS WRONG; '; end if;
  -- an old code that is not a phone's own, or no code: nothing is written, and the answer is the same
  select md5(string_agg(id || coalesce(notes, '') || said, '|' order by id)) into snap from public.leads; n := (select count(*) from public.leads);
  foreach mt in array array['nonsense', repeat('A', 43), (j->>'token'), ''] loop j3 := pg_temp.rw_form2(mt, 'Rwcode', 'rw-code' || n || '@example.com', 'rw-net-51' || n); n := n + 1; if coalesce(((select string_agg(k, ',' order by k) from jsonb_object_keys(j3) k) = (select string_agg(k, ',' order by k) from jsonb_object_keys(j) k)), false) then out := out || 'an old code that proves nothing changes no answer; '; good := good + 1; else bad := bad + 1; out := out || 'AN OLD CODE THAT PROVES NOTHING CHANGES NO ANSWER IS WRONG; '; end if; end loop;
  if coalesce((snap = (select md5(string_agg(id || coalesce(notes, '') || said, '|' order by id)) from public.leads where contact_id is null or contact_id not in (select id from public.crm_contacts where last_name = 'Rwcode'))), false) then out := out || 'and writes nothing on any lead; '; good := good + 1; else bad := bad + 1; out := out || 'AND WRITES NOTHING ON ANY LEAD IS WRONG; '; end if;   -- (live has leads with no person yet)
  select * into s from public.report_signups where email_ask = 'rw-ann1@example.com'; for n in 1 .. 14 loop perform pg_temp.rw_form2(j->>'phone', 'Rwmany' || chr(96 + n), 'rw-many' || n || '@example.com', 'rw-net-52' || n); end loop;
  if coalesce(((select (length(notes) - length(replace(notes, 'has since given another email', ''))) / length('has since given another email') = 10 from public.leads where id = s.lead_id)), false) then out := out || 'one line a sign-up, and ten a day at most; '; good := good + 1; else bad := bad + 1; out := out || 'ONE LINE A SIGN-UP, AND TEN A DAY AT MOST IS WRONG; '; end if;
  -- a sale text reader: the first email in place, with its 3 a day; after that the form
  delete from public.offer_hits where kind like 'report%';
  j := public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwtexter', 'mobile', '029 9999 9740', 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-55'); tk := pg_temp.rw_text('+642999999740', 'rw-net-55')->>'token'; select * into s from public.report_signups where last_name = 'Rwtexter';
  j := public.report_public_text_email(tk, 'rw-net-55', 'rw-texterr@example.com'); if coalesce((j->>'now' = 'true' and j->>'phone' = tk and (select id = s.id and lead_id = s.lead_id and instant_at is not null from public.report_signups where email_ask = 'rw-texterr@example.com')), false) then out := out || 'a sale text reader gives an email: the same sign-up, person and lead; '; good := good + 1; else bad := bad + 1; out := out || 'A SALE TEXT READER GIVES AN EMAIL: THE SAME SIGN-UP, PERSON AND LEAD IS WRONG; '; end if;
  if coalesce((public.report_public_text_email(tk, 'rw-net-55', 'rw-texter@example.com') = '{"ok": false, "reason": "other_email"}'::jsonb and (select email_ask = 'rw-texterr@example.com' from public.report_signups where id = s.id)), false) then out := out || 'another email after that is the form''s; '; good := good + 1; else bad := bad + 1; out := out || 'ANOTHER EMAIL AFTER THAT IS THE FORM''S IS WRONG; '; end if;
  for n in 1 .. 3 loop j2 := public.report_public_text_email(tk, 'rw-net-55' || n, 'rw-texterr@example.com'); end loop; if coalesce((j2->>'reason' = 'too_many_emails' and (select count(*) = 3 from public.offer_hits where kind = 'report_send' and net = 'sig:' || s.id)), false) then out := out || 'three emails a day, the first included; '; good := good + 1; else bad := bad + 1; out := out || 'THREE EMAILS A DAY, THE FIRST INCLUDED IS WRONG; '; end if;
  perform public.report_public_more(tk, 'rw-net-55', '{"call": true}'); j3 := pg_temp.rw_form2(tk, 'Rwtexter', 'rw-texter@example.com', 'rw-net-55'); select * into s2 from public.report_signups where id = (j3->>'id')::uuid;
  if coalesce((s2.id <> s.id and s2.way_in = 'report' and s2.mobile is null and s2.call_asked_at is null and (select signup_id = s.id and status = 'checked' from public.report_texts where mobile_e164 = '+642999999740') and (select call_asked_at is not null from public.report_signups where id = s.id) and exists (select 1 from public.crm_contact_methods where contact_id = s.contact_id and value_norm = '02999999740') and not exists (select 1 from public.crm_contact_methods where contact_id = s2.contact_id and value_norm = '02999999740')), false) then out := out || 'their number, texts and call stay with the first; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR NUMBER, TEXTS AND CALL STAY WITH THE FIRST IS WRONG; '; end if;
  begin perform public.report_public_text_email(j3->>'phone', 'rw-net-57', 'not an email'); bad := bad + 1; out := out || 'AN EMAIL THAT IS NOT ONE WAS ALLOWED; '; exception when others then if position('Please check your email address' in sqlerrm) > 0 then out := out || 'an email that is not one: refused; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL THAT IS NOT ONE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce(((select count(email_token_hash) = count(distinct email_token_hash) and count(token_hash) = count(distinct token_hash) from public.report_signups)), false) then out := out || 'no two rows share a code; '; good := good + 1; else bad := bad + 1; out := out || 'NO TWO ROWS SHARE A CODE IS WRONG; '; end if;
  j := pg_temp.rw_in('Rwjunk', 'rw-junk@example.com', 'rw-net-59'); update public.report_signups set lead_id = null where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwreal', 'rw-junk@example.com', 'rw-net-59b'); if coalesce(((select repeat_of is null and lead_id is not null from public.report_signups where id = (j2->>'id')::uuid)), false) then out := out || 'an email whose lead tim deleted makes a new lead; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL WHOSE LEAD TIM DELETED MAKES A NEW LEAD IS WRONG; '; end if;

  -- D. a stop goes to every request for a number that was checked
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  create function pg_temp.rw_pair(ln text, mob text, e text) returns jsonb language plpgsql as $f$   -- one number on a sign-up and on a repeat of another email's
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-net-' || ln); b jsonb;
  begin
    perform pg_temp.rw_in(ln || 'x', 'rw-' || lower(ln) || 'x@example.com', 'rw-net-' || ln || 'x'); b := pg_temp.rw_in(ln || 'y', 'rw-' || lower(ln) || 'x@example.com', 'rw-net-' || ln || 'y');
    perform public.report_public_texts(a->>'phone', 'rw-net-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob)); perform pg_temp.rw_text(e, 'rw-net-' || ln); update public.text_log set created_at = created_at - interval '2 days' where to_norm = e;
    perform public.report_public_texts(b->>'phone', 'rw-net-' || ln || 'y', jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob)); update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = e;
    return jsonb_build_object('a', a->>'phone', 'b', b->>'phone', 'a_id', a->>'id', 'b_id', b->>'id');
  end $f$;
  j := pg_temp.rw_pair('Rwpage', '029 9999 9750', '+642999999750'); perform public.report_public_texts(j->>'b', 'rw-net-60', '{"stop": true}'); if coalesce(((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'page') from public.report_texts where mobile_e164 = '+642999999750')), false) then out := out || 'stopped on one page: stopped on both rows; '; good := good + 1; else bad := bad + 1; out := out || 'STOPPED ON ONE PAGE: STOPPED ON BOTH ROWS IS WRONG; '; end if;
  j := pg_temp.rw_pair('Rwtap', '029 9999 9751', '+642999999751'); perform set_config('request.jwt.claims', agent, true); perform public.agent_report_text_stop((j->>'b_id')::uuid); perform set_config('request.jwt.claims', '', true); if coalesce(((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'tim') from public.report_texts where mobile_e164 = '+642999999751')), false) then out := out || 'stopped by tim on one lead: both; '; good := good + 1; else bad := bad + 1; out := out || 'STOPPED BY TIM ON ONE LEAD: BOTH IS WRONG; '; end if;
  j := pg_temp.rw_pair('Rwreply', '029 9999 9752', '+642999999752'); perform public.text_stop_number('+642999999752', 'reply', 'STOP'); if coalesce(((select count(*) = 2 and bool_and(status = 'stopped' and stop_how = 'reply') from public.report_texts where mobile_e164 = '+642999999752')), false) then out := out || 'stopped by a stop reply: both; '; good := good + 1; else bad := bad + 1; out := out || 'STOPPED BY A STOP REPLY: BOTH IS WRONG; '; end if;
  j := pg_temp.rw_in('Rwnew', 'rw-unch@example.com', 'rw-net-61'); perform public.report_public_texts(j->>'phone', 'rw-net-61', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9753"}'); update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = '+642999999753';
  j2 := pg_temp.rw_in('Rwrude', 'rw-rude@example.com', 'rw-net-62'); update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999999753'; perform public.report_public_texts(j2->>'phone', 'rw-net-62', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9753"}'); perform public.report_public_texts(j2->>'phone', 'rw-net-62', '{"stop": true}');
  if coalesce(((select status = 'checked' from public.report_texts where signup_id = (j->>'id')::uuid)), false) then out := out || 'a number only typed, never checked, stops nobody else''s; '; good := good + 1; else bad := bad + 1; out := out || 'A NUMBER ONLY TYPED, NEVER CHECKED, STOPS NOBODY ELSE''S IS WRONG; '; end if;

  -- E. another phone's texts meet the sign-up's when it opens the link: one number becomes one request; two numbers stay two
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-64'); mt := j->>'token'; tk := j->>'phone'; j2 := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-65'); tk2 := j2->>'phone';
  perform public.report_public_texts(tk, 'rw-net-64', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9760"}'); update public.text_log set status = 'sent', sent_at = now(), created_at = created_at - interval '3 days' where to_norm = '+642999999760';
  perform public.report_public_texts(tk2, 'rw-net-65', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9760"}'); perform pg_temp.rw_text('+642999999760', 'rw-net-65');
  j3 := public.report_public_report_kept(mt, 'rw-net-65', tk2);
  if coalesce((j3->>'mine' = 'true' and j3->'texts'->>'state' = 'on' and j3->'texts'->'suburbs' = '["Rwhill"]'::jsonb and (select count(*) = 2 and count(consent_words) = 2 from public.report_texts where mobile_e164 = '+642999999760') and (select count(*) = 2 from public.text_log x join public.report_texts y on y.id = x.ref_id where x.to_norm = '+642999999760')), false) then out := out || 'one number on both: each keeps its request, with its own yes, and every text sent is still listed; '; good := good + 1; else bad := bad + 1; out := out || 'ONE NUMBER ON BOTH: EACH KEEPS ITS REQUEST, WITH ITS OWN YES, AND EVERY TEXT SENT IS STILL LISTED IS WRONG; '; end if;
  update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999760'; perform public.report_public_texts(tk2, 'rw-net-65', '{"stop": true}'); if coalesce(((select count(*) = 1 from public.report_texts where mobile_e164 = '+642999999760' and status = 'stopped' and checked_at is not null) and public.report_text_page_stopped('+642999999760')), false) then out := out || 'and a stop on it holds; '; good := good + 1; else bad := bad + 1; out := out || 'AND A STOP ON IT HOLDS IS WRONG; '; end if; perform public.report_public_texts(tk2, 'rw-net-65', '{"suburbs": ["Rwhill"]}');
  j2 := pg_temp.rw_in('Rwboth', 'rw-both@example.com', 'rw-net-66'); tk2 := j2->>'phone'; perform public.report_public_texts(tk2, 'rw-net-66', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9761"}'); perform public.report_public_more(tk2, 'rw-net-66', '{"timing": "soon"}');
  j3 := public.report_public_report_kept(mt, 'rw-net-66', tk2); j := pg_temp.rw_tim((select lead_id from public.report_signups where email = 'rw-both@example.com'));
  if coalesce((j3->>'mine' = 'true' and j3->'more'->>'timing' = 'soon' and j3->'texts'->>'mobile' = '029 9999 9761' and public.report_public_report(mt, 'rw-net-65')->'texts'->>'state' = 'stopped' and jsonb_array_length(j) = 3 and j->2->>'same' = 'true' and j->2->'timing' = 'null'::jsonb), false) then out := out || 'two numbers: the answers join, that phone keeps its own number, and tim sees it as theirs; '; good := good + 1; else bad := bad + 1; out := out || 'TWO NUMBERS: THE ANSWERS JOIN, THAT PHONE KEEPS ITS OWN NUMBER, AND TIM SEES IT AS THEIRS IS WRONG; '; end if;
  j := public.report_public_texts(tk2, 'rw-net-66', '{"stop": true}'); if coalesce((j->'texts'->>'state' = 'stopped' and not exists (select 1 from public.report_texts where mobile_e164 in ('+642999999760', '+642999999761') and status <> 'stopped')), false) then out := out || 'and its stop ends every number of theirs; '; good := good + 1; else bad := bad + 1; out := out || 'AND ITS STOP ENDS EVERY NUMBER OF THEIRS IS WRONG; '; end if;
  -- a household: someone else's phone gave the email under another name and did not open the link
  j := pg_temp.rw_in('Rwhome', 'rw-house@example.com', 'rw-net-67'); perform public.report_public_more(pg_temp.rw_in('Rwson', 'rw-house@example.com', 'rw-net-68')->>'phone', 'rw-net-68', '{"timing": "soon"}'); j2 := pg_temp.rw_in('Rwhome', 'rw-house@example.com', 'rw-net-69'); perform public.report_public_more(j2->>'phone', 'rw-net-69', '{"timing": "year"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-69', j2->>'phone');
  if coalesce(((select notes like '%not confirmed: another phone gave the email rw-house@example.com as Rwtest Rwson.%' and notes like '%confirmed since: another phone gave the email rw-house@example.com as Rwtest Rwhome.%' from public.leads where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid))), false) then out := out || 'only the phone that opened it is confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'ONLY THE PHONE THAT OPENED IT IS CONFIRMED IS WRONG; '; end if;

  -- F. a call from another phone, whatever state the lead is in
  delete from public.offer_hits where kind like 'report%';
  j := pg_temp.rw_in('Rwcall', 'rw-call@example.com', 'rw-net-70'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwcaller', 'rw-call@example.com', 'rw-net-71', 'Rwpat'); tk2 := j2->>'phone'; update public.leads set notes = repeat('x', 15001) where id = s.lead_id;
  perform public.report_public_texts(tk2, 'rw-net-71', '{"call": true, "mobile": "029 9999 9770"}'); j3 := public.report_public_more(tk2, 'rw-net-71', '{"call": true, "address": "4 Rwcall Road, Rwvale"}');
  if coalesce(((select title = 'Call Rwtest. Another phone asked for a call too, not confirmed: Rwpat Rwcaller' and due_at <= now() and source = 'report_trail:1' from public.crm_tasks where lead_id = s.lead_id and done_at is null) and j3->'person'->>'repeat' = 'step' and (select length(notes) = 15001 from public.leads where id = s.lead_id)), false) then out := out || 'the follow-up already there comes forward, says it is not confirmed, and is still the follow-up; no room in the notes loses nothing; '; good := good + 1; else bad := bad + 1; out := out || 'THE FOLLOW-UP ALREADY THERE COMES FORWARD, SAYS IT IS NOT CONFIRMED, AND IS STILL THE FOLLOW-UP; NO ROOM IN THE NOTES LOSES NOTHING IS WRONG; '; end if;
  perform public.report_public_mailed((j2->>'id')::uuid, 'call', 'the sender said no'); j3 := pg_temp.rw_tim(s.lead_id); if coalesce((j3->1->>'call_mail_error' = 'the sender said no' and j3->1->>'address' = '4 Rwcall Road, Rwvale' and j3->1->'texts'->'call'->>'mobile' = '029 9999 9770' and j3->1->>'email_typed' = 'rw-call@example.com' and j3->1->'email' = 'null'::jsonb), false) then out := out || 'an email to tim that failed is on the lead, with what the phone gave; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL TO TIM THAT FAILED IS ON THE LEAD, WITH WHAT THE PHONE GAVE IS WRONG; '; end if;
  j3 := public.report_public_more(tk2, 'rw-net-71', '{"call": true}'); if coalesce((not (j3 ? 'call_new') and j3->'more'->>'call' = 'true'), false) then out := out || 'asked once; '; good := good + 1; else bad := bad + 1; out := out || 'ASKED ONCE IS WRONG; '; end if;
  update public.crm_tasks set title = 'Tim''s own words', due_at = now() + interval '5 days', source = 'lead' where lead_id = s.lead_id and done_at is null; update public.report_signups set call_asked_at = now() - interval '20 days' where id = (j2->>'id')::uuid; update public.crm_tasks set created_at = now() - interval '30 days' where lead_id = s.lead_id;
  perform public.report_known_step(x) from public.report_signups x where x.id = (j2->>'id')::uuid; if coalesce(((select title = 'Tim''s own words' and due_at <= now() from public.crm_tasks where lead_id = s.lead_id and done_at is null)), false) then out := out || 'tim''s own step keeps his words and comes forward; '; good := good + 1; else bad := bad + 1; out := out || 'TIM''S OWN STEP KEEPS HIS WORDS AND COMES FORWARD IS WRONG; '; end if;
  update public.crm_tasks set done_at = now() - interval '1 day' where lead_id = s.lead_id and done_at is null; perform public.report_known_step(x) from public.report_signups x where x.id = (j2->>'id')::uuid; if coalesce(((select title = 'Call Rwpat Rwcaller: asked on another phone, not confirmed' from public.crm_tasks where lead_id = s.lead_id and done_at is null)), false) then out := out || 'with no step there, one is made; '; good := good + 1; else bad := bad + 1; out := out || 'WITH NO STEP THERE, ONE IS MADE IS WRONG; '; end if;
  update public.leads set notes = '' where id = s.lead_id; perform public.report_public_report_kept(j->>'token', 'rw-net-71', tk2); if coalesce(((select title = 'Call Rwpat Rwcaller: asked on another phone' from public.crm_tasks where lead_id = s.lead_id and done_at is null)), false) then out := out || 'and it says so, by name, once that phone opens the link; '; good := good + 1; else bad := bad + 1; out := out || 'AND IT SAYS SO, BY NAME, ONCE THAT PHONE OPENS THE LINK IS WRONG; '; end if;
  j2 := pg_temp.rw_in('Rwfile', 'rw-call@example.com', 'rw-net-72'); update public.leads set became_file_at = now() where id = s.lead_id; j3 := public.report_public_more(j2->>'phone', 'rw-net-72', '{"call": true}'); if coalesce((j3->'person'->>'repeat' = 'file' and j3->'person'->>'step' = 'false'), false) then out := out || 'a lead that is a file gets no step from it, and tim''s email says so; '; good := good + 1; else bad := bad + 1; out := out || 'A LEAD THAT IS A FILE GETS NO STEP FROM IT, AND TIM''S EMAIL SAYS SO IS WRONG; '; end if;
  for n in 1 .. 14 loop perform public.report_public_more(j2->>'phone', 'rw-net-72', jsonb_build_object('address', n || ' Rwspam Road, Rwvale')); end loop; if coalesce(((select (length(notes) - length(replace(notes, 'Sales report, ', ''))) / length('Sales report, ') from public.leads where id = s.lead_id) = 10), false) then out := out || 'at most ten lines a day; '; good := good + 1; else bad := bad + 1; out := out || 'AT MOST TEN LINES A DAY IS WRONG; '; end if;

  -- G. the robot guard and the limits
  select count(*) into n from public.report_signups;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwbot', 'email', 'rw-bot@example.com', 'stamp', stamp), 'rw-net-73', true); if coalesce((j->>'reason' = 'spam' and (select count(*) from public.report_signups) = n), false) then out := out || 'a robot: nothing kept; '; good := good + 1; else bad := bad + 1; out := out || 'A ROBOT: NOTHING KEPT IS WRONG; '; end if;
  begin perform pg_temp.rw_in('Rwbad', 'a@b', 'rw-net-74'); bad := bad + 1; out := out || 'A BAD EMAIL WAS ALLOWED; '; exception when others then if position('Please check your email address' in sqlerrm) > 0 then out := out || 'a bad email: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A BAD EMAIL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  for n in 1 .. 4 loop j := pg_temp.rw_in('Rwcap', 'rw-cap@example.com', 'rw-net-75' || n); end loop; if coalesce((j->>'send' = 'false' and j->>'reason' = 'already_sent' and public.report_public_report(j->>'phone', 'rw-net-754')->>'ok' = 'true'), false) then out := out || 'a fourth email a day to one address is not sent; the report still opens; '; good := good + 1; else bad := bad + 1; out := out || 'A FOURTH EMAIL A DAY TO ONE ADDRESS IS NOT SENT; THE REPORT STILL OPENS IS WRONG; '; end if;
  for n in 1 .. 6 loop j := pg_temp.rw_in('Rwnet', 'rw-net' || n || '@example.com', 'rw-net-76'); end loop; if coalesce((j->>'reason' = 'busy_network'), false) then out := out || 'five sign-ups in ten minutes from one place; '; good := good + 1; else bad := bad + 1; out := out || 'FIVE SIGN-UPS IN TEN MINUTES FROM ONE PLACE IS WRONG; '; end if;

  -- H. two goals joined, one sign-up confirmed: "Email not confirmed" only for an email that isn't
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoina', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-74'); update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwjoinb', 'email', 'rw-goal@example.com', 'stamp', stamp), 'rw-net-75'); perform public.report_public_report(j2->>'token', 'rw-net-76'); select * into s2 from public.report_signups where id = (j2->>'id')::uuid;
  update public.report_signups set lead_id = s2.lead_id where id = (j->>'id')::uuid; perform set_config('request.jwt.claims', agent, true);
  if coalesce(((select count(*) = 2 and count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text) and (select count(e->>'email_typed') = 0 from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'another' = 'false')), false) then out := out || 'the same email confirmed on the other one: nothing says it is not; '; good := good + 1; else bad := bad + 1; out := out || 'THE SAME EMAIL CONFIRMED ON THE OTHER ONE: NOTHING SAYS IT IS NOT IS WRONG; '; end if;
  if coalesce(((select array_agg(e->>'email_elsewhere') from jsonb_array_elements(public.agent_report_signups(s2.lead_id)) e where e->>'email_elsewhere' is not null) = array['rw-goal@example.com']), false) then out := out || 'and the lead page can say where it is confirmed; '; good := good + 1; else bad := bad + 1; out := out || 'AND THE LEAD PAGE CAN SAY WHERE IT IS CONFIRMED IS WRONG; '; end if;
  update public.report_signups set email_ask = 'rw-goal2@example.com' where id = (j->>'id')::uuid; if coalesce(((select count(e->>'email_typed') = 1 from jsonb_array_elements(public.agent_report_follow()) e where e->>'lead_id' = s2.lead_id::text)), false) then out := out || 'an email that really is not confirmed still says so; '; good := good + 1; else bad := bad + 1; out := out || 'AN EMAIL THAT REALLY IS NOT CONFIRMED STILL SAYS SO IS WRONG; '; end if; perform set_config('request.jwt.claims', '', true);

  -- I. two people, one email: Tim sees the second from the first tap, and nothing they give is put down as the first one's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('O''Rwtoné', 'rw-duo@example.com', 'rw-net-80', 'Rwjane'); mt := j->>'token'; tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid;
  perform pg_temp.rw_in('o''rwtone', 'rw-duo@example.com', 'rw-net-81', 'RW jane'); if coalesce(((select coalesce(notes, '') not like '%another phone%' from public.leads where id = s.lead_id) and jsonb_array_length(pg_temp.rw_tim(s.lead_id)) = 1), false) then out := out || 'the same name in other capitals, spaces and accents is the same person: nothing to say; '; good := good + 1; else bad := bad + 1; out := out || 'THE SAME NAME IN OTHER CAPITALS, SPACES AND ACCENTS IS THE SAME PERSON: NOTHING TO SAY IS WRONG; '; end if;
  j2 := pg_temp.rw_in('Rwtwo', 'rw-duo@example.com', 'rw-net-82', 'Rwbob'); tk2 := j2->>'phone'; j3 := pg_temp.rw_tim(s.lead_id);
  if coalesce(((select notes like 'Sales report, % not confirmed: another phone gave the email rw-duo@example.com as Rwbob Rwtwo.' from public.leads where id = s.lead_id) and j3->1->>'last_name' = 'Rwtwo' and j3->1 @> '{"another": true, "same": false, "other_name": true, "confirmed": false}'), false) then out := out || 'another name: a line and a row for tim at once, with nothing else given; '; good := good + 1; else bad := bad + 1; out := out || 'ANOTHER NAME: A LINE AND A ROW FOR TIM AT ONCE, WITH NOTHING ELSE GIVEN IS WRONG; '; end if;
  if coalesce(((j - 'id' - 'phone' - 'token' - 'send') = (j2 - 'id' - 'phone' - 'token' - 'send' - 'reason') or j2->'first_name' = 'null'::jsonb), false) then out := out || 'and only the email''s greeting is any different; '; good := good + 1; else bad := bad + 1; out := out || 'AND ONLY THE EMAIL''S GREETING IS ANY DIFFERENT IS WRONG; '; end if;
  j3 := public.report_public_more(tk2, 'rw-net-82', '{"address": "8 Rwduo Street, Rwvale", "timing": "soon", "own": "here", "own_in": "Rwvale", "call": true}'); perform public.report_public_texts(tk2, 'rw-net-82', '{"call": true, "mobile": "029 9999 9781"}'); perform public.report_public_texts(tk2, 'rw-net-82', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9780"}'); perform pg_temp.rw_text('+642999999780', 'rw-net-82');
  if coalesce((j3->'person'->>'name' = 'Rwbob Rwtwo' and (select title like '%Rwbob Rwtwo%' from public.crm_tasks where lead_id = s.lead_id and done_at is null)), false) then out := out || 'the call email and the step name who asked; '; good := good + 1; else bad := bad + 1; out := out || 'THE CALL EMAIL AND THE STEP NAME WHO ASKED IS WRONG; '; end if;
  select jsonb_agg(x->>'last_name' order by o) into j3 from jsonb_array_elements(pg_temp.rw_page(s.contact_id)) with ordinality q(x, o); if coalesce((j3 = '["O''Rwtoné", "Rwtwo"]'::jsonb), false) then out := out || 'their own page (105): the sign-up, then the other name beside it; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR OWN PAGE (105): THE SIGN-UP, THEN THE OTHER NAME BESIDE IT IS WRONG; '; end if;
  j := public.report_public_report(mt, 'rw-net-80'); j3 := public.report_public_report(tk, 'rw-net-80'); if coalesce((j->>'ok' = 'true' and j->'first_name' = 'null'::jsonb and j3->>'first_name' = 'Rwjane' and public.report_public_report(tk2, 'rw-net-82')->>'first_name' = 'Rwbob'), false) then out := out || 'the emailed link greets nobody by name; each phone reads the name typed on it; '; good := good + 1; else bad := bad + 1; out := out || 'THE EMAILED LINK GREETS NOBODY BY NAME; EACH PHONE READS THE NAME TYPED ON IT IS WRONG; '; end if;
  j3 := public.report_public_report_kept(mt, 'rw-net-82', tk2); select * into s from public.report_signups where id = s.id; select * into s2 from public.report_signups where id = (j2->>'id')::uuid; select * into l from public.leads where id = s.lead_id;
  if coalesce((j3->>'mine' = 'true' and j3->>'first_name' = 'Rwbob' and j3->'more' @> '{"address": true, "timing": "soon", "call": true}' and j3->'texts'->>'state' = 'on' and not (j3 ? 'mail')), false) then out := out || 'when that phone opens the link it goes on with its own report, under its own name; '; good := good + 1; else bad := bad + 1; out := out || 'WHEN THAT PHONE OPENS THE LINK IT GOES ON WITH ITS OWN REPORT, UNDER ITS OWN NAME IS WRONG; '; end if;
  if coalesce((s.address = '' and s.timing is null and s.own_home is null and s.call_asked_at is null and l.property_id is null and l.said not like '%Rwduo%' and not exists (select 1 from public.report_texts where signup_id = s.id) and not exists (select 1 from public.crm_contact_methods where value_norm in ('02999999780', '02999999781'))), false) then out := out || 'its address, home, call and mobiles are nowhere on the first person; '; good := good + 1; else bad := bad + 1; out := out || 'ITS ADDRESS, HOME, CALL AND MOBILES ARE NOWHERE ON THE FIRST PERSON IS WRONG; '; end if;
  if coalesce((l.notes like '%, confirmed since: another phone gave the email rw-duo@example.com as Rwbob Rwtwo. It gave the address 8 Rwduo Street, Rwvale, %asked Tim to call them.%' and l.notes not like '%, not confirmed%' and (select title like '%Rwbob Rwtwo' and title not like '%not confirmed%' from public.crm_tasks where lead_id = l.id and done_at is null)), false) then out := out || 'confirmed in the notes and on the step, by name; '; good := good + 1; else bad := bad + 1; out := out || 'CONFIRMED IN THE NOTES AND ON THE STEP, BY NAME IS WRONG; '; end if;
  j3 := pg_temp.rw_tim(l.id); if coalesce((j3->1 @> '{"last_name": "Rwtwo", "other_name": true, "confirmed": true, "same": false, "address": "8 Rwduo Street, Rwvale", "own_home": "in Rwvale"}' and j3->1->'texts'->>'mobile' = '029 9999 9780' and j3->1->'texts'->'call'->>'mobile' = '029 9999 9781'), false) then out := out || 'and everything it gave stays on its own row for tim; '; good := good + 1; else bad := bad + 1; out := out || 'AND EVERYTHING IT GAVE STAYS ON ITS OWN ROW FOR TIM IS WRONG; '; end if;
  j3 := public.report_public_more(tk2, 'rw-net-82', '{"consent": true}'); if coalesce((j3->>'ok' = 'true' and not (select consent from public.report_signups where id = s.id) and (select consent and consent_words is not null from public.report_signups where id = s2.id)), false) then out := out || 'a yes to the market update is its own, never the first one''s; '; good := good + 1; else bad := bad + 1; out := out || 'A YES TO THE MARKET UPDATE IS ITS OWN, NEVER THE FIRST ONE''S IS WRONG; '; end if;
  -- the same on a lead Tim has closed: he is told, by the name of whoever opened it, once
  j := pg_temp.rw_in('Rwshut', 'rw-shut2@example.com', 'rw-net-83', 'Rwjane'); select * into s from public.report_signups where id = (j->>'id')::uuid; j2 := pg_temp.rw_in('Rwshuttwo', 'rw-shut2@example.com', 'rw-net-84', 'Rwbob'); update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = s.lead_id;
  j3 := public.report_public_report_kept(j->>'token', 'rw-net-84', j2->>'phone'); tr := array[public.report_public_notice(j2->>'phone')::text, ''];
  if coalesce((j3->>'notice' = 'true' and tr[1]::jsonb @> '[{"name": "Rwbob Rwshuttwo", "lead_name": "Rwjane Rwshut", "email": "rw-shut2@example.com"}]' and jsonb_array_length(tr[1]::jsonb) = 1), false) then out := out || 'a second name on a closed lead still reaches tim, by the notice; '; good := good + 1; else bad := bad + 1; out := out || 'A SECOND NAME ON A CLOSED LEAD STILL REACHES TIM, BY THE NOTICE IS WRONG; '; end if;
  perform public.report_public_mailed((tr[1]::jsonb->0->>'id')::uuid, 'closed', null); if coalesce((jsonb_array_length(public.report_public_notice(j2->>'phone')) = 0 and (select status = 'closed' from public.leads where id = s.lead_id)), false) then out := out || 'once, and the lead stays closed; '; good := good + 1; else bad := bad + 1; out := out || 'ONCE, AND THE LEAD STAYS CLOSED IS WRONG; '; end if;

  -- J. a stop is never lost, whoever gives a number next
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-85'); mt := j->>'token'; tk := j->>'phone'; select * into s from public.report_signups where id = (j->>'id')::uuid; perform public.report_public_report(mt, 'rw-net-86');
  perform public.report_public_texts(mt, 'rw-net-86', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9785"}'); perform pg_temp.rw_text('+642999999785', 'rw-net-86'); select * into q from public.report_texts where mobile_e164 = '+642999999785'; update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999785';
  j2 := pg_temp.rw_in('Rwstopnew', 'rw-stopnew@example.com', 'rw-net-87'); foreach mt in array array[tk, j2->>'phone'] loop perform public.report_public_texts(mt, 'rw-net-87', '{"suburbs": ["Rwhill"], "mobile": "029 9999 9786"}'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999786'; end loop;
  if coalesce(((select to_jsonb(x) = to_jsonb(q) from public.report_texts x where x.id = q.id)), false) then out := out || 'a phone that only typed the email gives another number: the confirmed person''s texts are as they were; '; good := good + 1; else bad := bad + 1; out := out || 'A PHONE THAT ONLY TYPED THE EMAIL GIVES ANOTHER NUMBER: THE CONFIRMED PERSON''S TEXTS ARE AS THEY WERE IS WRONG; '; end if;
  if coalesce(((public.report_public_report(tk, 'rw-net-87')->'texts') = (public.report_public_report(j2->>'phone', 'rw-net-87')->'texts')), false) then out := out || 'and it is told what a phone with a new email is told; '; good := good + 1; else bad := bad + 1; out := out || 'AND IT IS TOLD WHAT A PHONE WITH A NEW EMAIL IS TOLD IS WRONG; '; end if;
  mt := j->>'token'; perform public.report_public_texts(mt, 'rw-net-86', '{"stop": true}'); select * into q from public.report_texts where id = q.id; if coalesce((q.status = 'stopped' and public.report_text_page_stopped('+642999999785')), false) then out := out || 'they stop them; '; good := good + 1; else bad := bad + 1; out := out || 'THEY STOP THEM IS WRONG; '; end if;
  perform public.report_public_texts(tk, 'rw-net-87', '{"stop": true}'); perform public.report_public_texts(tk, 'rw-net-87', '{"suburbs": ["Rwvale", "Rwhill"], "mobile": "029 9999 9787"}');
  if coalesce(((select to_jsonb(x) = to_jsonb(q) from public.report_texts x where x.id = q.id) and q.consent_words is not null and q.consent_at is not null and public.report_text_page_stopped('+642999999785')), false) then out := out || 'that phone gives one more number: the stop, the words and their time are all still there; '; good := good + 1; else bad := bad + 1; out := out || 'THAT PHONE GIVES ONE MORE NUMBER: THE STOP, THE WORDS AND THEIR TIME ARE ALL STILL THERE IS WRONG; '; end if;
  perform public.report_public_report_kept(mt, 'rw-net-87', tk); if coalesce(((select to_jsonb(x) - 'by_mail' = to_jsonb(q) - 'by_mail' from public.report_texts x where x.id = q.id) and public.report_text_page_stopped('+642999999785')), false) then out := out || 'and when it opens the link; '; good := good + 1; else bad := bad + 1; out := out || 'AND WHEN IT OPENS THE LINK IS WRONG; '; end if;
  -- a repeat's request with a stop, meeting one on the sign-up
  j2 := pg_temp.rw_in('Rwstop', 'rw-stop@example.com', 'rw-net-88'); perform public.report_public_texts(j2->>'phone', 'rw-net-88', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9788"}'); perform pg_temp.rw_text('+642999999788', 'rw-net-88'); perform public.report_public_texts(j2->>'phone', 'rw-net-88', '{"stop": true}'); perform public.report_public_report_kept(mt, 'rw-net-88', j2->>'phone');
  if coalesce((public.report_text_page_stopped('+642999999788') and public.report_text_page_stopped('+642999999785')), false) then out := out || 'a stop on another phone''s row is kept when the two are joined; '; good := good + 1; else bad := bad + 1; out := out || 'A STOP ON ANOTHER PHONE''S ROW IS KEPT WHEN THE TWO ARE JOINED IS WRONG; '; end if;
  -- their own number changed after a stop: the stop is kept as a note, until that number says yes again itself
  update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'; j := pg_temp.rw_in('Rwswap', 'rw-swapnum@example.com', 'rw-net-89'); tk := j->>'phone'; perform public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); perform pg_temp.rw_text('+642999999789', 'rw-net-89'); perform public.report_public_texts(tk, 'rw-net-89', '{"stop": true}');
  perform public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9790"}');
  if coalesce((public.report_text_page_stopped('+642999999789') and not public.text_stopped('+642999999789') and (select body like 'Stopped on their report, % Said yes %: By tapping, you agree%' from public.text_log where to_norm = '+642999999789' and purpose = 'page_stop')), false) then out := out || 'their own number changed after a stop: the stop, and what they had said yes to, are kept; '; good := good + 1; else bad := bad + 1; out := out || 'THEIR OWN NUMBER CHANGED AFTER A STOP: THE STOP, AND WHAT THEY HAD SAID YES TO, ARE KEPT IS WRONG; '; end if;
  j2 := pg_temp.rw_in('Rwlater', 'rw-later@example.com', 'rw-net-90'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = '+642999999789' and status <> 'note'; perform public.report_public_texts(j2->>'phone', 'rw-net-90', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); if coalesce((public.report_text_page_stopped('+642999999789')), false) then out := out || 'somebody else only typing it does not lift it; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEBODY ELSE ONLY TYPING IT DOES NOT LIFT IT IS WRONG; '; end if;
  if coalesce(((select x.status = 'note' from public.text_log x where x.to_norm = '+642999999789' order by x.created_at desc, x.sent_at nulls first limit 1) and not exists (select 1 from public.text_log x where x.to_norm = '+642999999789' and x.status = 'queued')), false) then out := out || 'and no text goes to it; '; good := good + 1; else bad := bad + 1; out := out || 'AND NO TEXT GOES TO IT IS WRONG; '; end if;
  update public.text_log set created_at = created_at - interval '1 minute' where to_norm = '+642999999789' and purpose = 'page_stop'; j3 := public.report_public_texts(tk, 'rw-net-89', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9789"}'); if coalesce((j3->'texts'->>'state' = 'on' and j3->'send' = 'null'::jsonb and not public.report_text_page_stopped('+642999999789')), false) then out := out || 'its own owner giving it again, on the report whose text it opened, does; '; good := good + 1; else bad := bad + 1; out := out || 'ITS OWN OWNER GIVING IT AGAIN, ON THE REPORT WHOSE TEXT IT OPENED, DOES IS WRONG; '; end if;

  -- K. the limits hold whatever is pressed, in whatever order: one place for a day, then one address from everywhere
  delete from public.offer_hits where kind like 'report%'; select count(*) into n from public.leads; snap := n::text; select count(*) into n from public.report_signups; ph := array[]::text[];
  for i in 1 .. 60 loop
    j := pg_temp.rw_form2(ph[cardinality(ph)], 'Rwloop', 'rw-loop' || i || '@example.com', 'rw-net-91'); if j ? 'phone' then ph := ph || (j->>'phone'); end if;
    j := public.report_public_text_email(ph[1 + i % cardinality(ph)], 'rw-net-91', 'rw-loopb' || i || '@example.com'); if j->>'reason' <> 'other_email' then ph[1] := 'moved'; end if;
    perform public.report_public_text_email(x, 'rw-net-91', (select email_ask from public.report_signups where token_hash = public.report_token_hash(x))) from unnest(ph[1:2]) x where i % 3 = 0;
    update public.offer_hits set at = at - interval '11 minutes' where net = public.offer_net('rw-net-91');
  end loop;
  if coalesce((ph[1] <> 'moved' and (select count(*) from public.report_signups) - n <= 10 and (select count(*) from public.leads) - snap::int <= 10 and (select count(*) between 1 and 10 from public.offer_hits where kind = 'report_send' and net not like 'sig:%')), false) then out := out || 'one place, 60 rounds of the form, another email and send it again: never more than the form''s ten sign-ups, leads or emails a day; '; good := good + 1; else bad := bad + 1; out := out || 'ONE PLACE, 60 ROUNDS OF THE FORM, ANOTHER EMAIL AND SEND IT AGAIN: NEVER MORE THAN THE FORM''S TEN SIGN-UPS, LEADS OR EMAILS A DAY IS WRONG; '; end if;
  out := out || '[' || (select count(*) from public.report_signups) - n || ' sign-ups, ' || (select count(*) from public.leads) - snap::int || ' leads, ' || (select count(*) from public.offer_hits where kind = 'report_send' and net not like 'sig:%') || ' emails] ';
  delete from public.offer_hits where kind like 'report%';
  for i in 1 .. 12 loop
    j := pg_temp.rw_in('Rwtarget', 'rw-target@example.com', 'rw-net-92' || i, case when i % 2 = 0 then 'Rwbob' else 'Rwtest' end); perform public.report_public_text_email(j->>'phone', 'rw-net-93' || i, 'rw-target@example.com'); perform pg_temp.rw_form2(j->>'phone', 'Rwtarget', 'rw-target@example.com', 'rw-net-94' || i);
  end loop;
  if coalesce(((select count(*) = 3 from public.offer_hits where kind = 'report_send' and net not like 'sig:%')), false) then out := out || 'one address, from 36 places: three emails a day; '; good := good + 1; else bad := bad + 1; out := out || 'ONE ADDRESS, FROM 36 PLACES: THREE EMAILS A DAY IS WRONG; '; end if;

  -- L. a phone's own live texts stay on its report once it has opened the emailed link, and one stop there ends every number on the sign-up
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  -- signs up on a phone; the link is opened on a laptop, which asks with number A (tapped or not); the phone asks with B and taps its text; then the phone opens the link
  create function pg_temp.rw_nums(ln text, tapped boolean, opened boolean) returns jsonb language plpgsql as $f$
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-l-' || ln); k int := (select count(*) from public.report_signups); ma text := '029 9996 ' || (1000 + k); mb text := '029 9995 ' || (1000 + k); j jsonb;
  begin
    perform public.report_public_report(a->>'token', 'rw-ll-' || ln); perform public.report_public_texts(a->>'token', 'rw-ll-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', ma)); if tapped then perform pg_temp.rw_text(public.report_text_e164(ma), 'rw-ll-' || ln); end if;
    perform public.report_public_texts(a->>'phone', 'rw-l-' || ln, jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mb)); perform pg_temp.rw_text(public.report_text_e164(mb), 'rw-l-' || ln);
    if opened then j := public.report_public_report_kept(a->>'token', 'rw-l-' || ln, a->>'phone'); end if;
    return jsonb_build_object('id', a->>'id', 'phone', a->>'phone', 'link', a->>'token', 'a', ma, 'b', mb, 'ea', public.report_text_e164(ma), 'eb', public.report_text_e164(mb), 'j', j->'texts');
  end $f$;
  -- what is still on or waiting, on a sign-up and every phone of its email
  create function pg_temp.rw_live(x uuid) returns text language sql as $f$
    select coalesce(string_agg(t.mobile || ' ' || t.status, ', ' order by t.mobile), 'none') from public.report_texts t join public.report_signups s on s.id = t.signup_id where t.kind = 'sold' and t.status <> 'stopped' and (s.id = x or s.repeat_of = x) $f$;
  for i in 0 .. 3 loop
    j := pg_temp.rw_nums('Rwnum' || chr(97 + i), i % 2 = 0, true); lid := (j->>'id')::uuid; mt := case when i < 2 then j->>'phone' else j->>'link' end; j2 := public.report_public_report(j->>'phone', 'rw-net-100');
    if coalesce((j->'j'->>'state' = 'on' and j->'j'->>'mobile' = j->>'b' and j->'j'->'suburbs' = '["Rwhill"]'::jsonb and j2->'texts'->>'state' = 'on' and j2->'texts'->>'mobile' = j->>'b'), false) then out := out || 'the phone still sees its own number once it has opened the link; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE STILL SEES ITS OWN NUMBER ONCE IT HAS OPENED THE LINK IS WRONG; '; end if;
    j3 := public.report_public_texts(mt, 'rw-net-100', '{"stop": true}');
    if coalesce((j3->'texts'->>'state' = 'stopped' and pg_temp.rw_live(lid) = 'none' and public.report_public_report(j->>'phone', 'rw-net-100')->'texts'->>'state' = 'stopped' and public.report_public_report(j->>'link', 'rw-net-100')->'texts'->>'state' = 'stopped'), false) then out := out || 'a stop there, from either code, ends every number on the sign-up; '; good := good + 1; else bad := bad + 1; out := out || 'A STOP THERE, FROM EITHER CODE, ENDS EVERY NUMBER ON THE SIGN-UP IS WRONG; '; end if;
    if pg_temp.rw_live(lid) <> 'none' then out := out || '[shown as ' || (j3->'texts'->>'state') || ', still going: ' || pg_temp.rw_live(lid) || '] '; end if;
    j3 := public.report_public_texts(j->>'phone', 'rw-net-100', '{"suburbs": ["Rwhill"]}'); if coalesce((j3->'texts'->>'state' = 'on' and j3->'texts'->>'mobile' = j->>'b' and j3->'send' = 'null'::jsonb), false) then out := out || 'and that phone turns its own on again at once, with no text; '; good := good + 1; else bad := bad + 1; out := out || 'AND THAT PHONE TURNS ITS OWN ON AGAIN AT ONCE, WITH NO TEXT IS WRONG; '; end if;
  end loop;
  -- one of the two stopped by a STOP reply: the card shows the one that goes on, never "stopped"
  j := pg_temp.rw_nums('Rwnumr', true, true); perform public.text_stop_number(j->>'eb', 'reply', 'STOP'); j2 := public.report_public_report(j->>'phone', 'rw-net-101')->'texts'; if coalesce((j2->>'state' = 'on' and j2->>'mobile' = j->>'a'), false) then out := out || 'its own number stopped by a reply: the card shows the other, still on; '; good := good + 1; else bad := bad + 1; out := out || 'ITS OWN NUMBER STOPPED BY A REPLY: THE CARD SHOWS THE OTHER, STILL ON IS WRONG; '; end if;
  perform public.report_public_texts(j->>'phone', 'rw-net-101', '{"stop": true}'); if coalesce((pg_temp.rw_live((j->>'id')::uuid) = 'none'), false) then out := out || 'and stops it; '; good := good + 1; else bad := bad + 1; out := out || 'AND STOPS IT IS WRONG; '; end if;
  j := pg_temp.rw_nums('Rwnums', true, true); perform public.text_stop_number(j->>'ea', 'reply', 'STOP'); j2 := public.report_public_report(j->>'link', 'rw-net-101'); if coalesce((j2->'texts'->>'state' = 'on' and j2->'texts'->>'hidden' = 'true' and position(j->>'b' in j2::text) = 0), false) then out := out || 'on the link, with its number stopped by a reply: on, and the phone''s number not told; '; good := good + 1; else bad := bad + 1; out := out || 'ON THE LINK, WITH ITS NUMBER STOPPED BY A REPLY: ON, AND THE PHONE''S NUMBER NOT TOLD IS WRONG; '; end if;
  j3 := public.report_public_texts(j->>'link', 'rw-net-101', '{"suburbs": ["Rwvale", "Rwhill"]}'); if coalesce((j3->>'ok' = 'true' and position(j->>'b' in j3::text) = 0 and (select suburbs = '{Rwvale,Rwhill}' from public.report_texts where mobile_e164 = j->>'eb')), false) then out := out || 'its suburbs are changed there, and the number still not told; '; good := good + 1; else bad := bad + 1; out := out || 'ITS SUBURBS ARE CHANGED THERE, AND THE NUMBER STILL NOT TOLD IS WRONG; '; end if;
  -- before the phone has opened the link: its stop is its own only; the link's ends both. Its text's link opens on its own code, before and after
  j := pg_temp.rw_nums('Rwnumu', true, false); perform public.report_public_texts(j->>'phone', 'rw-net-102', '{"stop": true}'); if coalesce((pg_temp.rw_live((j->>'id')::uuid) = (j->>'a') || ' checked'), false) then out := out || 'a phone that only typed the email stops its own number, and no other; '; good := good + 1; else bad := bad + 1; out := out || 'A PHONE THAT ONLY TYPED THE EMAIL STOPS ITS OWN NUMBER, AND NO OTHER IS WRONG; '; end if;
  j := pg_temp.rw_nums('Rwnumv', true, false); perform public.report_public_texts(j->>'link', 'rw-net-102', '{"stop": true}'); if coalesce((pg_temp.rw_live((j->>'id')::uuid) = 'none'), false) then out := out || 'the link''s stop ends the phone''s number too; '; good := good + 1; else bad := bad + 1; out := out || 'THE LINK''S STOP ENDS THE PHONE''S NUMBER TOO IS WRONG; '; end if;
  j := pg_temp.rw_nums('Rwnumw', false, true); perform public.report_text_queue((select id from public.report_texts where mobile_e164 = j->>'eb'), j->>'eb', 'Rw', 'report_sold', 'rw', null); j2 := pg_temp.rw_text(j->>'eb', 'rw-net-103');
  if coalesce((j2->>'token' = j->>'phone' and j2->'texts'->>'state' = 'on' and j2->'texts'->>'mobile' = j->>'b'), false) then out := out || 'its next text opens its own report, on its own code; '; good := good + 1; else bad := bad + 1; out := out || 'ITS NEXT TEXT OPENS ITS OWN REPORT, ON ITS OWN CODE IS WRONG; '; end if;
  j3 := pg_temp.rw_text(j->>'ea', 'rw-net-103'); if coalesce((j3->'texts'->>'state' = 'on'), false) then out := out || 'and the other number''s text, tapped, says on; '; good := good + 1; else bad := bad + 1; out := out || 'AND THE OTHER NUMBER''S TEXT, TAPPED, SAYS ON IS WRONG; '; end if; perform public.report_public_texts(j->>'phone', 'rw-net-103', '{"stop": true}'); if coalesce((pg_temp.rw_live((j->>'id')::uuid) = 'none'), false) then out := out || 'one stop still ends both; '; good := good + 1; else bad := bad + 1; out := out || 'ONE STOP STILL ENDS BOTH IS WRONG; '; end if;
  -- a lead Tim closed, then the form again with the same email and name: a stop on either report ends both; never one under another name
  for i in 0 .. 1 loop
    j := pg_temp.rw_nums('Rwolder' || chr(97 + i), true, true); update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
    j2 := pg_temp.rw_in('Rwolder' || chr(97 + i), 'rw-rwolder' || chr(97 + i) || '@example.com', 'rw-net-10' || (6 + i)); perform public.report_public_report_kept(j2->>'token', 'rw-net-10' || (6 + i), j2->>'phone');
    perform public.report_public_texts(j2->>'phone', 'rw-net-10' || (6 + i), jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9983 000' || i)); perform pg_temp.rw_text('+64299983000' || i, 'rw-net-10' || (6 + i));
    j3 := pg_temp.rw_in('Rwpartner', 'rw-rwolder' || chr(97 + i) || '@example.com', 'rw-net-108' || i); perform public.report_public_report_kept(j2->>'token', 'rw-net-108' || i, j3->>'phone');
    perform public.report_public_texts(j3->>'phone', 'rw-net-108' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9982 000' || i)); perform pg_temp.rw_text('+64299982000' || i, 'rw-net-108' || i);
    if coalesce(((j2->>'id') <> (j->>'id') and (select repeat_of is null from public.report_signups where id = (j2->>'id')::uuid) and pg_temp.rw_live((j->>'id')::uuid) <> 'none' and (select count(*) = 2 from public.report_texts where status = 'checked' and mobile_e164 in ('+64299983000' || i, '+64299982000' || i))), false) then out := out || 'the form again after the lead was closed is a sign-up of its own, both with texts on; '; good := good + 1; else bad := bad + 1; out := out || 'THE FORM AGAIN AFTER THE LEAD WAS CLOSED IS A SIGN-UP OF ITS OWN, BOTH WITH TEXTS ON IS WRONG; '; end if;
    j3 := public.report_public_texts(case when i = 0 then j2 else j end->>'phone', 'rw-net-109', '{"stop": true}');
    if coalesce((j3->'texts'->>'state' = 'stopped' and pg_temp.rw_live((j->>'id')::uuid) = 'none' and (select status = 'stopped' from public.report_texts where mobile_e164 = '+64299983000' || i) and (select status = 'checked' from public.report_texts where mobile_e164 = '+64299982000' || i)), false) then out := out || 'a stop on either ends both, and not the texts of someone else with that email; '; good := good + 1; else bad := bad + 1; out := out || 'A STOP ON EITHER ENDS BOTH, AND NOT THE TEXTS OF SOMEONE ELSE WITH THAT EMAIL IS WRONG; '; end if;
  end loop;
  -- a number from a phone that never opened its link, stopped there, on a closed lead: typed on the next sign-up of that email and name it is nobody's proven
  -- number, so nothing goes on and nothing says it was checked. One the link gave, or whose phone opened the link, is theirs: on again at once
  for i in 0 .. 1 loop
    j := pg_temp.rw_nums('Rwprove' || chr(97 + i), true, i = 1); perform public.report_public_texts(j->>'phone', 'rw-net-109a' || i, '{"stop": true}'); perform public.report_public_texts(j->>'link', 'rw-net-109a' || i, '{"stop": true}'); update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
    update public.text_log set created_at = created_at - interval '2 days' where to_norm in (j->>'ea', j->>'eb');
    j2 := pg_temp.rw_in('Rwprove' || chr(97 + i), 'rw-rwprove' || chr(97 + i) || '@example.com', 'rw-net-109b' || i); perform public.report_public_report_kept(j2->>'token', 'rw-net-109b' || i, j2->>'phone');
    j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('call', true, 'mobile', j->>'b')); if coalesce(((j3->>'checked')::boolean = (i = 1)), false) then out := out || 'the phone''s number on a new sign-up, for a call: checked only if that phone opened the link; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE''S NUMBER ON A NEW SIGN-UP, FOR A CALL: CHECKED ONLY IF THAT PHONE OPENED THE LINK IS WRONG; '; end if;
    update public.text_log set created_at = created_at - interval '2 days' where to_norm = j->>'eb';
    j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'b')); if coalesce((j3->'texts'->>'state' = case i when 1 then 'on' else 'waiting' end and not exists (select 1 from public.text_log where to_norm = j->>'eb' and status in ('sending', 'sent') and created_at > now() - interval '1 minute' and ref_id in (select id from public.report_texts where signup_id = (j2->>'id')::uuid))), false) then out := out || 'and for the sale texts: on only then, and no text goes; '; good := good + 1; else bad := bad + 1; out := out || 'AND FOR THE SALE TEXTS: ON ONLY THEN, AND NO TEXT GOES IS WRONG; '; end if;
    if i = 0 then j3 := public.report_public_texts(j2->>'phone', 'rw-net-109b' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'a')); if coalesce((j3->'texts'->>'state' = 'on'), false) then out := out || 'the number given through the link is theirs: on at once; '; good := good + 1; else bad := bad + 1; out := out || 'THE NUMBER GIVEN THROUGH THE LINK IS THEIRS: ON AT ONCE IS WRONG; '; end if; end if;
  end loop;
  -- the same on the one sign-up: the link's holder types the number that phone gave and stopped. And a sale texts sign-up from before 110, where
  -- nothing says which phone opened the link
  j := pg_temp.rw_nums('Rwprovec', true, false); perform public.report_public_texts(j->>'phone', 'rw-net-109c', '{"stop": true}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm in (j->>'ea', j->>'eb');
  j3 := public.report_public_texts(j->>'link', 'rw-net-109d', jsonb_build_object('call', true, 'mobile', j->>'b')); if coalesce((j3->>'checked' is distinct from 'true'), false) then out := out || 'the link''s holder types the phone''s stopped number for a call: not checked; '; good := good + 1; else bad := bad + 1; out := out || 'THE LINK''S HOLDER TYPES THE PHONE''S STOPPED NUMBER FOR A CALL: NOT CHECKED IS WRONG; '; end if;
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = j->>'eb'; j3 := public.report_public_texts(j->>'link', 'rw-net-109d', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', j->>'b'));
  if coalesce((j3->'texts'->>'state' is distinct from 'on' and j3->'send' is not distinct from 'null'::jsonb and not exists (select 1 from public.report_texts where mobile_e164 = j->>'eb' and status = 'checked')), false) then out := out || 'nor for the sale texts: nothing goes on, and no text goes; '; good := good + 1; else bad := bad + 1; out := out || 'NOR FOR THE SALE TEXTS: NOTHING GOES ON, AND NO TEXT GOES IS WRONG; '; end if;
  j3 := public.report_public_texts(j->>'phone', 'rw-net-109c', '{"suburbs": ["Rwvale"]}'); if coalesce((j3->'texts'->>'state' = 'on' and j3->'texts'->>'mobile' = j->>'b'), false) then out := out || 'the phone itself turns its own on again at once; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE ITSELF TURNS ITS OWN ON AGAIN AT ONCE IS WRONG; '; end if;
  j := pg_temp.rw_in('Rwproved', 'rw-proved@example.com', 'rw-net-109e'); perform public.report_public_texts(j->>'phone', 'rw-net-109e', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0001"}'); perform pg_temp.rw_text('+642999810001', 'rw-net-109e'); perform public.report_public_texts(j->>'phone', 'rw-net-109e', '{"stop": true}'); perform public.report_public_report(j->>'token', 'rw-net-109f');
  update public.report_signups set instant_at = null, phone_says = null, email = 'rw-proved@example.com' where id = (j->>'id')::uuid; update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999810001'; update public.leads set status = 'closed', closed_reason = 'not_selling', closed_at = now() where id = (select lead_id from public.report_signups where id = (j->>'id')::uuid);
  j2 := pg_temp.rw_in('Rwproved', 'rw-proved@example.com', 'rw-net-109g'); perform public.report_public_report_kept(j2->>'token', 'rw-net-109g', j2->>'phone'); j3 := public.report_public_texts(j2->>'phone', 'rw-net-109g', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0001"}');
  if coalesce((j2->>'id' <> j->>'id' and j3->'texts'->>'state' = 'waiting' and j3->'send' = 'null'::jsonb), false) then out := out || 'a stopped number on a sale texts sign-up from before 110 is not taken as proven either; '; good := good + 1; else bad := bad + 1; out := out || 'A STOPPED NUMBER ON A SALE TEXTS SIGN-UP FROM BEFORE 110 IS NOT TAKEN AS PROVEN EITHER IS WRONG; '; end if;
  -- that phone's own code, on its own sign-up from before 110: another number, then back to the first, is on at once
  j := pg_temp.rw_in('Rwprovee', 'rw-provee@example.com', 'rw-net-109h'); perform public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0002"}'); perform pg_temp.rw_text('+642999810002', 'rw-net-109h'); perform public.report_public_report_kept(j->>'token', 'rw-net-109h', j->>'phone');
  update public.report_signups set instant_at = null, phone_says = null, email = 'rw-provee@example.com' where id = (j->>'id')::uuid; perform public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0003"}'); update public.text_log set created_at = created_at - interval '2 days' where to_norm like '+64299981000%';
  j3 := public.report_public_texts(j->>'phone', 'rw-net-109h', '{"suburbs": ["Rwvale"], "mobile": "029 9981 0002"}'); if coalesce((j3->'texts'->>'state' = 'on' and j3->'send' = 'null'::jsonb), false) then out := out || 'a phone goes back to its own checked number on a sign-up from before 110: on at once; '; good := good + 1; else bad := bad + 1; out := out || 'A PHONE GOES BACK TO ITS OWN CHECKED NUMBER ON A SIGN-UP FROM BEFORE 110: ON AT ONCE IS WRONG; '; end if;
  -- the same for a call: a number given through the link does not take the place of the phone's own
  j := pg_temp.rw_in('Rwnumc', 'rw-numc@example.com', 'rw-net-104'); perform public.report_public_report(j->>'token', 'rw-net-105'); perform public.report_public_texts(j->>'token', 'rw-net-105', '{"call": true, "mobile": "029 9994 0001"}'); perform public.report_public_texts(j->>'phone', 'rw-net-104', '{"call": true, "mobile": "029 9994 0002"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-104', j->>'phone');
  if coalesce((public.report_public_texts(j->>'phone', 'rw-net-104', '{"call": true}')->>'mobile' = '029 9994 0002' and public.report_public_report(j->>'phone', 'rw-net-104')->'texts'->>'call_mobile' = '029 9994 0002'), false) then out := out || 'a call asked for on the phone uses the phone''s own number; '; good := good + 1; else bad := bad + 1; out := out || 'A CALL ASKED FOR ON THE PHONE USES THE PHONE''S OWN NUMBER IS WRONG; '; end if;

  -- M. the texts card counts with the forms: ten a day from one network, and 20 from one IPv6 /48
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days'; ph := array[]::text[];
  for i in 1 .. 45 loop ph := ph || (pg_temp.rw_in('Rwsaved', 'rw-saved' || i || '@example.com', 'rw-saved-' || i)->>'phone'); if i % 9 = 0 then delete from public.offer_hits where kind like 'report%'; end if; end loop;
  update public.report_signups set created_at = created_at - interval '9 days', instant_at = instant_at - interval '9 days', opened_at = opened_at - interval '9 days', last_opened_at = last_opened_at - interval '9 days', email_asked_at = email_asked_at - interval '9 days' where last_name = 'Rwsaved';
  delete from public.offer_hits where kind like 'report%'; tr := array[]::text[]; snap := '';
  for d in 1 .. 3 loop
    n := 0;
    for i in 1 .. 72 loop   -- every 20 minutes, by every way there is
      mt := '02' || (29990000 + d * 100 + i);
      j := case i % 4 when 0 then public.report_public_text_signup(jsonb_build_object('first_name', 'Rwtest', 'last_name', 'Rwpress', 'mobile', mt, 'suburbs', jsonb_build_array('Rwvale'), 'stamp', stamp), 'rw-net-110')
        when 1 then public.report_public_texts(ph[1 + (i + d * 72) % 45], 'rw-net-110', jsonb_build_object('call', true, 'mobile', mt)) else public.report_public_texts(ph[1 + (i + d * 72) % 45], 'rw-net-110', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mt)) end;
      if j ? 'send' and j->'send' <> 'null'::jsonb then n := n + 1; perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rwp-' || d || '-' || i, null); end if;
      if i % 4 = 1 and not (j->>'ok' = 'true' and j->>'mobile' = mt) then snap := 'a call was lost'; end if;
      update public.offer_hits set at = at - interval '20 minutes' where kind like 'report%'; update public.text_log set created_at = created_at - interval '20 minutes' where created_at > now() - interval '9 days';
    end loop;
    tr := tr || n::text;
  end loop;
  if coalesce(((select bool_and(x::int between 1 and 10) from unnest(tr) x)), false) then out := out || 'one network, 45 saved codes, 216 presses over three days: never more than ten texts a day; '; good := good + 1; else bad := bad + 1; out := out || 'ONE NETWORK, 45 SAVED CODES, 216 PRESSES OVER THREE DAYS: NEVER MORE THAN TEN TEXTS A DAY IS WRONG; '; end if; out := out || '[texts a day: ' || array_to_string(tr, ', ') || '] '; if coalesce((snap = ''), false) then out := out || 'and every call was kept for tim; '; good := good + 1; else bad := bad + 1; out := out || 'AND EVERY CALL WAS KEPT FOR TIM IS WRONG; '; end if;
  delete from public.offer_hits where kind like 'report%'; insert into public.offer_hits (kind, net, at) select 'report_signup', public.offer_net('rw-net-111'), now() - interval '1 hour' from generate_series(1, 10);
  if coalesce((public.report_public_texts(ph[1], 'rw-net-111', '{"suburbs": ["Rwhill"], "mobile": "029 9993 0001"}') - 'texts' @> '{"ok": false, "reason": "busy_texts"}'::jsonb and not exists (select 1 from public.report_texts where mobile_e164 = '+642999930001')), false) then out := out || 'past it: try again tomorrow, and nothing kept; '; good := good + 1; else bad := bad + 1; out := out || 'PAST IT: TRY AGAIN TOMORROW, AND NOTHING KEPT IS WRONG; '; end if;
  j := public.report_public_texts(ph[1], 'rw-net-111', '{"call": true, "mobile": "029 9993 0002"}'); if coalesce((j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->>'mobile' = '029 9993 0002'), false) then out := out || 'a call past it is kept, with no text; '; good := good + 1; else bad := bad + 1; out := out || 'A CALL PAST IT IS KEPT, WITH NO TEXT IS WRONG; '; end if;
  delete from public.offer_hits where kind like 'report%'; n := 0;
  for i in 1 .. 25 loop j := public.report_public_texts(ph[10 + i], 'rw-net-112-' || i, jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9992 ' || (1000 + i), 'wide', '2001:db8:9::/48')); if j ? 'send' and j->'send' <> 'null'::jsonb then n := n + 1; end if; end loop;
  if coalesce((n = 20), false) then out := out || 'one ipv6 /48, 25 of its networks: 20 texts a day, as the form; '; good := good + 1; else bad := bad + 1; out := out || 'ONE IPV6 /48, 25 OF ITS NETWORKS: 20 TEXTS A DAY, AS THE FORM IS WRONG; '; end if;
  -- an open home on one wifi: each person signs up and gives a mobile inside the report. Nobody is stopped before the form stops them
  delete from public.offer_hits where kind like 'report%'; n := 0;
  for i in 1 .. 11 loop
    j := pg_temp.rw_in('Rwopenhome', 'rw-openhome' || i || '@example.com', 'rw-net-113');
    if j->>'ok' = 'true' then j2 := public.report_public_texts(j->>'phone', 'rw-net-113', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9991 ' || (1000 + i))); if j2 ? 'send' and j2->'send' <> 'null'::jsonb then n := n + 1; end if; end if;
    update public.offer_hits set at = at - interval '15 minutes' where kind like 'report%'; update public.report_signups set created_at = created_at - interval '15 minutes' where last_name = 'Rwopenhome';
  end loop;
  if coalesce((n = 10 and j->>'reason' = 'busy_network'), false) then out := out || 'an open home on one wifi: ten sign up and all ten get their text; the eleventh is stopped by the form; '; good := good + 1; else bad := bad + 1; out := out || 'AN OPEN HOME ON ONE WIFI: TEN SIGN UP AND ALL TEN GET THEIR TEXT; THE ELEVENTH IS STOPPED BY THE FORM IS WRONG; '; end if;
  delete from public.offer_hits where kind like 'report%'; n := 0; for i in 1 .. 4 loop j := pg_temp.rw_in('Rwquick', 'rw-quick' || i || '@example.com', 'rw-net-114'); j2 := public.report_public_texts(j->>'phone', 'rw-net-114', jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', '029 9990 ' || (1000 + i))); if j2 ? 'send' and j2->'send' <> 'null'::jsonb then n := n + 1; end if; end loop;
  if coalesce((n = 4 and pg_temp.rw_in('Rwquick', 'rw-quickfive@example.com', 'rw-net-114')->>'ok' = 'true'), false) then out := out || 'four in the same few minutes, and a fifth still signs up; '; good := good + 1; else bad := bad + 1; out := out || 'FOUR IN THE SAME FEW MINUTES, AND A FIFTH STILL SIGNS UP IS WRONG; '; end if;
  j2 := public.report_public_texts(j->>'phone', 'rw-net-114', '{"suburbs": ["Rwvale"], "mobile": "029 9990 2000"}'); if coalesce((j2->>'reason' = 'busy_texts'), false) then out := out || 'a second number from the same sign-up counts like one more form; '; good := good + 1; else bad := bad + 1; out := out || 'A SECOND NUMBER FROM THE SAME SIGN-UP COUNTS LIKE ONE MORE FORM IS WRONG; '; end if;

  -- N. a number stopped on the page, typed by someone else: nothing goes to it, and their screen is any number's
  delete from public.offer_hits where kind like 'report%'; update public.text_log set created_at = created_at - interval '3 days' where created_at > now() - interval '3 days';
  j := pg_temp.rw_in('Rwheld', 'rw-held@example.com', 'rw-net-120'); tk := j->>'phone'; perform public.report_public_texts(tk, 'rw-net-120', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); perform pg_temp.rw_text('+642999890001', 'rw-net-120'); perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}');
  update public.text_log set created_at = created_at - interval '40 days' where to_norm = '+642999890001';
  -- everything a phone is told that types this number on the card, and for a call; then another phone that asks for a call first
  create function pg_temp.rw_types(ln text, mob text) returns text language plpgsql as $f$
  declare a jsonb := pg_temp.rw_in(ln, 'rw-' || lower(ln) || '@example.com', 'rw-t-' || ln); r jsonb := '[]'; x jsonb; card jsonb := jsonb_build_object('suburbs', jsonb_build_array('Rwvale'), 'mobile', mob); ring jsonb := jsonb_build_object('call', true, 'mobile', mob);
  begin
    foreach x in array array[card, jsonb_build_object('suburbs', jsonb_build_array('Rwhill'), 'mobile', mob), '{"stop": true}', card, ring]::jsonb[] loop r := r || jsonb_build_array(public.report_public_texts(a->>'phone', 'rw-t-' || ln, x) - 'send'); end loop;
    r := r || jsonb_build_array(public.report_public_report(a->>'phone', 'rw-t-' || ln)->'texts'); update public.text_log set created_at = created_at - interval '3 days' where to_norm = public.report_text_e164(mob);
    a := pg_temp.rw_in(ln || 'b', 'rw-' || lower(ln) || 'b@example.com', 'rw-t-' || ln); foreach x in array array[ring, card]::jsonb[] loop r := r || jsonb_build_array(public.report_public_texts(a->>'phone', 'rw-t-' || ln, x) - 'send'); end loop;
    return replace((r || jsonb_build_array(public.report_public_report(a->>'phone', 'rw-t-' || ln)->'texts'))::text, mob, 'MOBILE');
  end $f$;
  tr := array[pg_temp.rw_types('Rwany', '029 9989 0002'), pg_temp.rw_types('Rwstoppedno', '029 9989 0001')]; if coalesce((tr[1] = tr[2] and tr[1] like '%"texted": true%' and tr[1] like '%"already_texted": true%' and tr[1] like '%texted_today%'), false) then out := out || 'typing a stopped number, and any other: every answer is the same; '; good := good + 1; else bad := bad + 1; out := out || 'TYPING A STOPPED NUMBER, AND ANY OTHER: EVERY ANSWER IS THE SAME IS WRONG; '; end if;
  if tr[1] <> tr[2] then out := out || E'\n[A] ' || tr[1] || E'\n[B] ' || tr[2] || E'\n'; end if;
  if coalesce(((select count(*) = 2 from public.text_log where to_norm = '+642999890002' and status = 'queued') and not exists (select 1 from public.text_log where to_norm = '+642999890001' and status = 'queued')), false) then out := out || 'texts to the other number, and none to the stopped one; '; good := good + 1; else bad := bad + 1; out := out || 'TEXTS TO THE OTHER NUMBER, AND NONE TO THE STOPPED ONE IS WRONG; '; end if;
  j2 := pg_temp.rw_tim((select lead_id from public.report_signups where last_name = 'Rwstoppedno'))->0->'texts'; if coalesce((j2->'sent'->0->>'status' = 'note' and j2->'sent'->0->>'body' = 'No text went: whoever has this number has stopped these texts.'), false) then out := out || 'and tim can see that none went; '; good := good + 1; else bad := bad + 1; out := out || 'AND TIM CAN SEE THAT NONE WENT IS WRONG; '; end if;
  j2 := public.report_public_texts(tk, 'rw-net-120', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); if coalesce((j2->'texts'->>'state' = 'on' and j2->'send' = 'null'::jsonb and not public.report_text_page_stopped('+642999890001')), false) then out := out || 'its own owner turns them on again from their own report, at once; '; good := good + 1; else bad := bad + 1; out := out || 'ITS OWN OWNER TURNS THEM ON AGAIN FROM THEIR OWN REPORT, AT ONCE IS WRONG; '; end if;
  -- on their other phone, which has its own number, and has opened the link; then after Tim's "Turn texts back on"
  j3 := pg_temp.rw_in('Rwheld', 'rw-held@example.com', 'rw-net-121'); perform public.report_public_texts(j3->>'phone', 'rw-net-121', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0003"}'); perform public.report_public_report_kept(j->>'token', 'rw-net-121', j3->>'phone'); perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}');
  update public.text_log set created_at = created_at - interval '2 days' where to_norm = '+642999890001';
  j2 := public.report_public_texts(j3->>'phone', 'rw-net-121', '{"suburbs": ["Rwhill"], "mobile": "029 9989 0001"}'); if coalesce((j2->'texts'->>'state' = 'waiting' and j2->'send' = 'null'::jsonb), false) then out := out || 'but not from another phone of that email while the first has not opened its link: nothing goes on, and no text goes; '; good := good + 1; else bad := bad + 1; out := out || 'BUT NOT FROM ANOTHER PHONE OF THAT EMAIL WHILE THE FIRST HAS NOT OPENED ITS LINK: NOTHING GOES ON, AND NO TEXT GOES IS WRONG; '; end if;
  perform public.report_public_texts(tk, 'rw-net-120', '{"stop": true}'); select * into q from public.report_texts where signup_id = (j->>'id')::uuid and kind = 'sold';
  perform set_config('request.jwt.claims', agent, true); j2 := public.agent_report_text_start((j->>'id')::uuid, public.report_text_stop_mark(q.mobile_e164, q.stopped_at)); perform set_config('request.jwt.claims', '', true);
  if coalesce((j2->>'ok' = 'true' and public.report_public_report(tk, 'rw-net-120')->'texts'->>'state' = 'on'), false) then out := out || 'tim turns them back on: on; '; good := good + 1; else bad := bad + 1; out := out || 'TIM TURNS THEM BACK ON: ON IS WRONG; '; end if;
  j2 := public.report_public_texts(pg_temp.rw_in('Rwnewheld', 'rw-newheld@example.com', 'rw-net-122')->>'phone', 'rw-net-122', '{"suburbs": ["Rwvale"], "mobile": "029 9989 0001"}'); if coalesce((j2->'send'->>'to' = '+642999890001'), false) then out := out || 'and then a new sign-up that types it is texted, as any number; '; good := good + 1; else bad := bad + 1; out := out || 'AND THEN A NEW SIGN-UP THAT TYPES IT IS TEXTED, AS ANY NUMBER IS WRONG; '; end if;

  -- O. the smaller ones
  j := pg_temp.rw_in('Rwsub', 'rw-sub@example.com', 'rw-net-130'); tk := j->>'phone'; mt := j->>'token'; perform public.report_public_texts(tk, 'rw-net-130', '{"suburbs": ["Rwvale"], "mobile": "029 9988 0001"}'); perform pg_temp.rw_text('+642999880001', 'rw-net-130'); j2 := public.report_public_report(tk, 'rw-net-130');
  perform public.report_public_report(mt, 'rw-net-131'); j3 := public.report_public_texts(mt, 'rw-net-131', '{"suburbs": ["Rwhill", "Rwvale"]}'); if coalesce((j3->'texts'->'suburbs' = '["Rwhill", "Rwvale"]'::jsonb and (select suburbs = '{Rwhill,Rwvale}' from public.report_texts where mobile_e164 = '+642999880001')), false) then out := out || 'suburbs changed through the link: changed; '; good := good + 1; else bad := bad + 1; out := out || 'SUBURBS CHANGED THROUGH THE LINK: CHANGED IS WRONG; '; end if;
  if coalesce((public.report_public_report(tk, 'rw-net-130') = j2), false) then out := out || 'and the phone that only typed the email is not shown it; '; good := good + 1; else bad := bad + 1; out := out || 'AND THE PHONE THAT ONLY TYPED THE EMAIL IS NOT SHOWN IT IS WRONG; '; end if; j3 := public.report_public_texts(tk, 'rw-net-130', '{"suburbs": ["Rwvale"]}'); if coalesce((j3->'texts' = j2->'texts' and (select suburbs = '{Rwvale}' from public.report_texts where mobile_e164 = '+642999880001')), false) then out := out || 'its own change is the one that counts from then on; '; good := good + 1; else bad := bad + 1; out := out || 'ITS OWN CHANGE IS THE ONE THAT COUNTS FROM THEN ON IS WRONG; '; end if;
  perform public.report_public_texts(mt, 'rw-net-131', '{"suburbs": ["Rwhill"]}'); if coalesce((public.report_public_report_kept(mt, 'rw-net-130', tk)->'texts'->'suburbs' = '["Rwhill"]'::jsonb and public.report_public_report(tk, 'rw-net-130')->'texts'->'suburbs' = '["Rwhill"]'::jsonb), false) then out := out || 'once it opens the link itself it is shown; '; good := good + 1; else bad := bad + 1; out := out || 'ONCE IT OPENS THE LINK ITSELF IT IS SHOWN IS WRONG; '; end if;
  j := pg_temp.rw_in('Easton', 'rw-ann@example.com', 'rw-net-132', 'Ann'); j2 := pg_temp.rw_in('Aston', 'rw-ann@example.com', 'rw-net-133', 'Anne'); if coalesce(((select public.report_other(x) from public.report_signups x where x.id = (j2->>'id')::uuid)), false) then out := out || 'ann easton is not anne aston; '; good := good + 1; else bad := bad + 1; out := out || 'ANN EASTON IS NOT ANNE ASTON IS WRONG; '; end if;
  j := pg_temp.rw_nums('Rwcomp', true, false); lid := (select lead_id from public.report_signups where id = (j->>'id')::uuid); j2 := pg_temp.rw_tim(lid)->1; perform public.report_public_report_kept(j->>'link', 'rw-net-134', j->>'phone'); j3 := pg_temp.rw_tim(lid)->1;
  if coalesce((j2->>'companion' = 'true' and j3->>'companion' = 'true' and j2->'texts'->>'mobile' = j->>'b' and (select notes like '%: another number from the phone that signed up. It gave the mobile ' || (j->>'b') || ', checked by text.%' and notes not like '%another phone%' and notes not like '%not confirmed%' from public.leads where id = lid)), false) then out := out || 'the phone''s own number beside the link''s: tim is told it is another number from the phone that signed up; '; good := good + 1; else bad := bad + 1; out := out || 'THE PHONE''S OWN NUMBER BESIDE THE LINK''S: TIM IS TOLD IT IS ANOTHER NUMBER FROM THE PHONE THAT SIGNED UP IS WRONG; '; end if;

  -- ── what the table itself refuses ──
  begin insert into public.report_signups (token_hash, first_name, last_name, via, net_hash) values (repeat('a', 64), 'Rwtest', 'Rwnone', 'online', repeat('b', 64)); bad := bad + 1; out := out || 'A FORM SIGN-UP WITH NO EMAIL AT ALL WAS ALLOWED; '; exception when others then if position('report_signups_reach_check' in sqlerrm) > 0 then out := out || 'a form sign-up with no email at all: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A FORM SIGN-UP WITH NO EMAIL AT ALL FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin update public.report_signups set lead_id = lid where last_name = 'Rwfile'; bad := bad + 1; out := out || 'A REPEAT WITH A LEAD WAS ALLOWED; '; exception when others then if position('report_signups_instant_check' in sqlerrm) > 0 then out := out || 'a repeat with a lead: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A REPEAT WITH A LEAD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin update public.report_signups set phone_says = '[]' where last_name = 'Rwtypb'; bad := bad + 1; out := out || 'ANSWERS THAT ARE NOT A LIST OF ANSWERS WAS ALLOWED; '; exception when others then if position('report_signups_instant_check' in sqlerrm) > 0 then out := out || 'answers that are not a list of answers: refused; '; good := good + 1; else bad := bad + 1; out := out || 'ANSWERS THAT ARE NOT A LIST OF ANSWERS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.report_signup_join((select id from public.report_signups where last_name = 'Rwfile')); bad := bad + 1; out := out || 'JOINING A REPEAT WAS ALLOWED; '; exception when others then if position('A repeat has no lead' in sqlerrm) > 0 then out := out || 'joining a repeat: refused; '; good := good + 1; else bad := bad + 1; out := out || 'JOINING A REPEAT FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  out := case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) || ': ' || coalesce((select string_agg(x, '; ') from regexp_split_to_table(out, '; ') x where x ~ '(IS WRONG|WAS ALLOWED|FAILED IN OTHER WORDS)'), '') end || E'\n' || out;   -- what is wrong comes first, so a shortened answer still names it
  raise exception 'ROLLBACK %', out;
end $t$;
