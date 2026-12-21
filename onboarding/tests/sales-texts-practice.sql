-- Rollback test for migration 071 (the sales report's real names, no mobile on the form, and "Text me when a home sells near me").
-- Run with onboarding/tests/sales-texts-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no table, column, check, function, cron job, secret or row.
-- Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 068 and 069 applied first, with pg_cron, pg_net and 052's app_secrets (on live they are; on the local stand-in:
-- tests/sales-report-standin.sql's chain, then 068, 069, then tests/sales-texts-standin.sql).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (names
-- Rbtest-something, emails at example.com, suburbs Rbvale, Rbhill and Rbdale, mobiles 029 9999 97xx, Sales library rows of invented
-- suburbs), all undone by the final raise. It turns the off switch on inside the block only. Nothing is texted and nothing is emailed:
-- the texts and emails are the edge function's, which this block never calls; a text here is only a queued row in the log. It prints
-- counts and true/false only: never a name, number, address, email or figure from a real row. Applying 071 inside it takes the
-- sign-ups table's lock (a column changed) and the settings row's, so on live it is run at a quiet time.
do $t$
declare out text := ''; v_x text; j jsonb; j2 jsonb; ok boolean; v_n int; good text; v_body text; v_code text; v_code2 text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; guard_before text; trg_before text; pol_before text; leads_before text; signups_before text; contacts_before text; methods_before text;
  jobs_before text; settings_before text; secrets_before text; hits_before int;
  tka text; tkb text; tkc text; tkd text; tke text; sa uuid; sb uuid; sc uuid; sd uuid; se uuid; la uuid; lb uuid; lc uuid; ca uuid; cb uuid; cc uuid; v_c1 uuid; v_c2 uuid;
  v_r record; v_q record; v_lid uuid;
  so_ uuid := gen_random_uuid(); tko text; sf uuid; tkf text; v_code3 text; v_l1 uuid;
  sg uuid; tkg text; sh uuid; tkh text; si uuid; tki text; v_req uuid;
  sj uuid; tkj text; sk uuid; tkk text; sl uuid; tkl text; sm uuid; tkm text; v_n2 int;   -- (third review)
  sn uuid; tkn text; v_said text;   -- (fourth review)
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null or to_regprocedure('public.report_lives_in(public.report_signups, jsonb)') is null then
    raise exception 'STOPPED: 068 and 069 are not both applied here, so 071 was not run';
  end if;
  if to_regclass('public.app_secrets') is null or to_regprocedure('cron.schedule(text, text, text)') is null then raise exception 'STOPPED: no app_secrets (052) or pg_cron here, so 071 was not run'; end if;
  -- (review) a sign-up made before 071 with a one-letter name (live has one, opened): after 071 it must keep working (opened, more, its
  -- texts and a checked mobile, Tim's own updates). Made here before the snapshot below, so "no sign-up changed" still holds.
  insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash)
  values (so_, public.report_token_hash(public.report_token(so_)), 'J', 'Rbtest', 'rb-tx-old@example.com', '029 9999 9790', '02999999790', 'online', repeat('c', 64));
  tko := public.report_token(so_);
  -- ── before 071 ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into signups_before from public.report_signups q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into contacts_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into methods_before from public.crm_contact_methods q;
  select md5(coalesce(string_agg(jobname || ':' || schedule || ':' || md5(command), ',' order by jobname), '')) into jobs_before from cron.job;
  select md5(coalesce(string_agg((to_jsonb(q))::text, '|'), '')) into settings_before from public.offer_settings q;
  select md5(coalesce(string_agg(name || ':' || md5(value), ',' order by name), '')) into secrets_before from public.app_secrets;
  select count(*) into hits_before from public.offer_hits;

  alter table public.offer_settings add column texts_on boolean not null default false;
alter table public.offer_settings add column texts_replies_starved_at timestamptz, add column texts_starved_told_at timestamptz;
alter table public.offer_settings add column texts_replies_clean_at timestamptz, add column texts_stale_told_at timestamptz;

alter table public.report_signups alter column mobile drop not null, alter column mobile_norm drop not null;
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

alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind = any (array['info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change',
  'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide',
  'report_texts', 'report_text_open', 'report_text_cap']));

create table public.text_log (
  id uuid primary key default gen_random_uuid(),
  to_norm text check (to_norm ~ '^\+?[0-9]{3,20}$'),   -- the number texted (E.164), or the number a reply came from (none: a reply with no number)
  body text not null check (length(body) <= 1600),               -- the words sent (a link's code masked: ?s=…), the reply's words, or a note's
  purpose text not null check (purpose ~ '^[a-z_]{1,40}$'),      -- report_first, report_sold, report_call, reply, stop, stop_lifted, ...
  ref_kind text check (ref_kind ~ '^[a-z_]{1,40}$'),             -- what it is about (report_texts)
  ref_id uuid,
  provider_id text check (length(provider_id) <= 100),           -- MessageMedia's message id, or its reply id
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

create function public.report_text_e164(t text) returns text language sql immutable set search_path = public as $$
  select case when d ~ '^02[0-9]{7,9}$' then '+64' || substr(d, 2) when d ~ '^\+642[0-9]{7,9}$' then d end
    from (select case when coalesce(t, '') ~ '^[0-9 +().-]{1,20}$' then regexp_replace(t, '[ ().-]', '', 'g') else '' end d) x
$$;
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
create function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text each time a home in your suburb sells, with the price.',
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;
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
create function public.report_text_queue(p_req uuid, p_to text, p_body text, p_purpose text, p_code text, p_cut timestamptz) returns jsonb language plpgsql security definer set search_path = public as $$
declare lid uuid;
begin
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, code_hash)
  values (p_to, replace(p_body, '?s=' || p_code, '?s=…'), p_purpose, 'report_texts', p_req, encode(extensions.digest(p_code, 'sha256'), 'hex')) returning id into lid;
  if p_cut is not null then update public.report_texts set pending_to = p_cut where id = p_req; end if;
  return jsonb_build_object('log_id', lid, 'to', p_to, 'body', p_body);
end $$;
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
create function public.text_stopped(p_to text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select g.purpose = 'stop' from public.text_log g where g.to_norm = p_to and g.status = 'note' and g.purpose in ('stop', 'stop_lifted')
    order by g.created_at desc, (g.purpose = 'stop') desc limit 1), false)
$$;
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
create function public.report_texts_hold() returns text language sql stable security definer set search_path = public as $$
  select (select case when texts_replies_starved_at is not null then 'starved'
      when texts_on and (texts_replies_clean_at is null or texts_replies_clean_at < now() - interval '2 hours') then 'stale' end
    from public.offer_settings limit 1)
$$;
create function public.report_texts_held() returns boolean language sql stable security definer set search_path = public as $$
  select public.report_texts_hold() is not null
$$;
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
create function public.report_text_proven_by(p_signup uuid, p_to text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.report_texts x where x.signup_id = p_signup and x.mobile_e164 = p_to and x.checked_at is not null)
      or exists (select 1 from public.text_log g join public.report_texts o on o.id = g.ref_id where g.ref_kind = 'report_texts' and o.signup_id = p_signup
                   and g.to_norm = p_to and g.opened_at is not null)
$$;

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

create function public.report_text_proven(p_req uuid) returns boolean language plpgsql security definer set search_path = public as $$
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
  if not keep_old then update public.report_signups set mobile = r.mobile, mobile_norm = mn where id = s.id; end if;
  update public.report_texts set proven_at = now() where id = r.id;
  return true;
end $$;

create function public.report_public_texts(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; r public.report_texts; c public.report_texts; e164 text; mo text; ent text; on_ boolean; rows_ jsonb; code text; body text; snd jsonb; cap jsonb;
  newnum boolean; owed boolean; again boolean; first_ boolean; sales jsonb; fname text; w jsonb := public.report_texts_ask(); nhits int; pv text;
  proven boolean; recent boolean;   -- (third review)
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  if coalesce(p->>'stop', '') = 'true' then
    if r.id is not null and r.status <> 'stopped' then
      update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where id = r.id;
    end if;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', null);
  end if;
  mo := btrim(coalesce(p->>'mobile', ''));
  if coalesce(p->>'call', '') = 'true' then
    if mo = '' then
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
    insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to)
    values (s.id, 'sold', ent, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now()) returning * into r;   -- (third review) proven
  elsif newnum then
    update public.report_texts set suburb = ent, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
      checked_at = case when proven then now() end, proven_at = null,   -- (third review) proven
      stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(), seen_to = now(), pending_to = null where id = r.id returning * into r;
  elsif owed then
    update public.report_texts set suburb = ent, status = case when proven then 'checked' else 'waiting' end,   -- (third review) proven
      checked_at = case when proven then coalesce(checked_at, now()) end, proven_at = case when proven then proven_at end,   -- (third review)
      asked_at = case when proven then asked_at else now() end, stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(),
      seen_to = now(), pending_to = null where id = r.id returning * into r;
  else
    update public.report_texts set suburb = ent where id = r.id returning * into r;   -- a new suburb only: no new first text
  end if;
  if first_ then
    select coalesce(jsonb_agg(e order by (e->>3) desc, e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e where e->>2 = any (public.report_text_subs(ent)) order by (e->>3) desc, e->>1 limit 1) q;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_sold(ent, sales, public.report_text_link(code), true), 'report_first', code, null);
  end if;
  return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', snd, 'already_texted', again and r.status = 'waiting');
end $$;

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
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where id = r.id for update;
  if g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if g.to_norm = r.mobile_e164 and r.status in ('waiting', 'unchecked') then
    update public.report_texts set status = 'checked', checked_at = coalesce(checked_at, now()) where id = r.id returning * into r;
  end if;
  update public.text_log set opened_at = coalesce(opened_at, now()) where id = g.id;   -- (third review) the number proven by this text, kept for good
  if r.checked_at is not null and r.proven_at is null and g.to_norm = r.mobile_e164 then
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

create function public.report_texts_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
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
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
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

create function public.report_text_stop_words(p_words text) returns text language plpgsql immutable set search_path = public as $$
declare lw text := lower(btrim(regexp_replace(coalesce(p_words, ''), '\s+', ' ', 'g'))); lt text;
begin
  lt := btrim(regexp_replace(lw, '[[:punct:][:space:]]+$', ''));
  if lt in ('stop', 'stop all', 'unsubscribe', 'end', 'cancel', 'quit', 'opt out', 'optout', 'opt-out') then return 'bare'; end if;
  if (length(lw) <= 40 and lw ~ '\m(stop|unsubscribe)\M') or lw ~ '(stop texting|stop sending|no more texts)' then return 'stop'; end if;
  return null;
end $$;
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
    select * into g from public.text_log where provider_id = p_reply and status = 'reply';
    if g.error is not null and g.error not like '%; Tim to be told' then return jsonb_build_object('ok', true, 'again', true); end if;
    lid := g.id; w := g.body; fr := g.to_norm;
    if o.id is null and g.reply_to is not null then select * into o from public.text_log where id = g.reply_to; end if;
    via_ := coalesce(g.error like '%; matched by number only;%', false);   -- (sixth review) kept in its row for a retold email
  end if;
  bare := public.report_text_stop_words(w) is not distinct from 'bare';   -- (fourth review) the stop rule in one place
  stop_ := public.report_text_stop_words(w) is not null;
  select coalesce(array_agg(distinct x), '{}') into nums from unnest(array[public.report_text_e164(fr), o.to_norm]) x where x ~ '^\+642[0-9]{7,9}$';
  if stop_ and cardinality(nums) > 0 then
    for i in 1 .. cardinality(nums) loop
      n := n + public.text_stop_number(nums[i], 'reply', 'Replied: ' || left(w, 200));
    end loop;
    if bare and not via_ then
      update public.text_log set error = 'STOP: ' || n || ' stopped' where id = lid;
      return jsonb_build_object('ok', true, 'stop', true, 'stopped', n);
    end if;
    update public.text_log set error = 'STOP: ' || n || ' stopped' || case when via_ then '; matched by number only' else '' end || '; Tim to be told'
     where id = lid and error is null;
  end if;
  return jsonb_build_object('ok', true, 'stop', stop_, 'matched', stop_ and cardinality(nums) > 0, 'by_number', via_, 'stopped', n, 'tell_tim', true, 'log_id', lid,
    'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id), 'from', coalesce(fr, ''), 'words', w,
    'who', (select coalesce(jsonb_agg(jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'lead_id', s.lead_id) order by s.created_at), '[]'::jsonb)
              from public.report_signups s where exists (select 1 from public.report_texts r where r.signup_id = s.id
                and (r.mobile_e164 = fr or (o.ref_kind = 'report_texts' and r.id = o.ref_id)))));
end $$;

create function public.report_texts_reply_told(p_id uuid) returns void language sql security definer set search_path = public as $$
  update public.text_log set error = case when error like '%; Tim to be told' then replace(error, '; Tim to be told', '; Tim told by email') else 'Tim told by email' end
   where id = p_id and status = 'reply' and (error is null or error like '%; Tim to be told')
$$;

insert into public.app_secrets (name, value)
  values ('report_texts_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  on conflict (name) do nothing;
create function public.report_texts_secret() returns text language sql stable security definer set search_path = public as $$
  select value from public.app_secrets where name = 'report_texts_cron'
$$;

create function public.text_log_queue(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare lid uuid;
begin
  if public.text_stopped(p->>'to') then raise exception 'That number has asked us to stop texting it'; end if;
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then raise exception 'Texts are switched off'; end if;
  if public.report_texts_held() then raise exception 'Texts are paused: replies to texts may be missed'; end if;   -- (third review) no text of any kind while held
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id) values (p->>'to', p->>'body', p->>'purpose', nullif(p->>'ref_kind', ''), nullif(p->>'ref_id', '')::uuid)
  returning id into lid;
  return lid;
end $$;
create function public.text_log_result(p_id uuid, p_provider text, p_error text, p_unknown boolean default false) returns void language plpgsql security definer set search_path = public as $$
declare g public.text_log;
begin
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
      if g.purpose = 'report_call' then
        update public.report_texts set call_words = null, call_words_at = null where id = g.ref_id and kind = 'call' and mobile_e164 = g.to_norm;
      end if;
    end if;
  end if;
end $$;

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

create or replace function public.report_public_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb language plpgsql security definer set search_path = public as $$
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
  if length(regexp_replace(fn, '[^[:alpha:]]', '', 'g')) < 2 or length(regexp_replace(ln, '[^[:alpha:]]', '', 'g')) < 2 then raise exception 'Please write your first and last name in full'; end if;   -- 071
  if length(em) > 254 or em !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$' then raise exception 'Please check your email address'; end if;
  mn := case when mo = '' then null else public.crm_norm_value('mobile', mo) end;   -- 071: the form no longer asks for a mobile (an old page may still send one)
  if mo <> '' and (length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$') then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;   -- 071: only when one is sent
  mo := nullif(mo, '');   -- 071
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

create or replace function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at)
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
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

perform cron.unschedule(jobid) from cron.job where jobname in ('report-texts-daily', 'report-texts-replies');
perform cron.schedule('report-texts-daily', '0 21 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts)$cron$);
perform cron.schedule('report-texts-replies', '*/15 * * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_replies'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 60000)
  where exists (select 1 from public.text_log where status in ('sent', 'unknown')) or coalesce((select texts_on from public.offer_settings limit 1), false)$cron$);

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

  -- ── applying 071 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.leads q;
  out := out || case when v_x = leads_before then 'no lead changed; ' else 'A LEAD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.report_signups q;
  out := out || case when v_x = signups_before then 'no sign-up changed; ' else 'A SIGN-UP CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_contacts q;
  out := out || case when v_x = contacts_before then 'no person changed; ' else 'A PERSON CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_contact_methods q;
  out := out || case when v_x = methods_before then 'no way to reach anyone changed; ' else 'A CONTACT METHOD CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'texts_on' - 'texts_replies_starved_at' - 'texts_starved_told_at' - 'texts_replies_clean_at' - 'texts_stale_told_at')::text, '|'), '')) into v_x from public.offer_settings q;
  out := out || case when v_x = settings_before then 'the settings as they were, ' else 'THE SETTINGS CHANGED, ' end
    || 'with the off switch off: ' || (select not texts_on from public.offer_settings limit 1)
    || ', (third review) and texts not held, Tim not yet told: ' || (select texts_replies_starved_at is null and texts_starved_told_at is null from public.offer_settings limit 1)
    || ', (fourth review) no clean read of the replies yet, Tim not told of one: ' || (select texts_replies_clean_at is null and texts_stale_told_at is null from public.offer_settings limit 1)
    || ', and not held while the switch is off: ' || (not public.report_texts_held()) || '; ';
  select md5(coalesce(string_agg(name || ':' || md5(value), ',' order by name), '')) into v_x from public.app_secrets where name <> 'report_texts_cron';
  out := out || case when v_x = secrets_before then 'the other secrets unchanged, ' else 'ANOTHER SECRET CHANGED, ' end
    || 'the cron secret made here by the database (64 hex): ' || (select value ~ '^[0-9a-f]{64}$' from public.app_secrets where name = 'report_texts_cron') || '; ';
  select md5(coalesce(string_agg(jobname || ':' || schedule || ':' || md5(command), ',' order by jobname), '')) into v_x from cron.job where jobname not in ('report-texts-daily', 'report-texts-replies');
  out := out || case when v_x = jobs_before then 'the other cron jobs unchanged; ' else 'ANOTHER CRON JOB CHANGED; ' end;
  out := out || 'the two jobs: daily at 21:00 UTC and replies every 15 minutes, to the sales-report door with the secret header read at run time, the secret never in the job: ' || (
    (select count(*) from cron.job where jobname = 'report-texts-daily' and schedule = '0 21 * * *' and command like '%/functions/v1/sales-report%' and command like '%''texts_run''%'
       and command like '%''x-texts-secret'', public.report_texts_secret()%') = 1
    and (select count(*) from cron.job where jobname = 'report-texts-replies' and schedule = '*/15 * * * *' and command like '%''texts_replies''%'
       and command like '%''x-texts-secret'', public.report_texts_secret()%' and command like '%where exists (select 1 from public.text_log where status in (''sent'', ''unknown'')) or coalesce((select texts_on from public.offer_settings limit 1), false)%') = 1
    and not exists (select 1 from cron.job j, public.app_secrets a where a.name = 'report_texts_cron' and position(a.value in j.command) > 0)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('report_public_signup', 'report_public_report', 'agent_report_signups', 'report_text_e164', 'report_text_gsm', 'report_text_code', 'report_text_link',
       'report_texts_ask', 'report_text_entries', 'report_text_subs', 'report_text_sold', 'report_text_queue', 'report_text_cap', 'report_texts_state', 'report_text_proven',
       'report_public_texts', 'report_public_text_open', 'report_texts_run', 'report_texts_reply', 'report_texts_reply_told', 'report_texts_secret', 'text_log_queue', 'text_log_result',
       'text_stopped', 'text_stop_number', 'agent_report_text_stop', 'report_signups_names_full', 'report_texts_held', 'report_texts_replies_state', 'report_text_proven_by',
       'report_texts_hold', 'report_texts_stale_tell', 'report_text_stop_words');
  out := out || case when v_x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger
   where not tgisinternal and tgname not in ('touch_report_texts', 'report_signups_names_full');
  out := out || case when v_x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q where q.tablename not in ('text_log', 'report_texts');
  out := out || case when v_x = pol_before then 'no other policy changed; ' else 'A POLICY CHANGED; ' end;
  out := out || 'the names rule a trigger on a new sign-up or a changed name only (no names check), the mobile pair check not validated: ' || (
    not exists (select 1 from pg_constraint where conrelid = 'public.report_signups'::regclass and conname = 'report_signups_names_full')
    and (select count(*) from pg_constraint where conrelid = 'public.report_signups'::regclass and conname = 'report_signups_mobile_pair' and not convalidated) = 1
    and (select count(*) from pg_trigger where tgrelid = 'public.report_signups'::regclass and tgname = 'report_signups_names_full' and pg_get_triggerdef(oid) like '%BEFORE INSERT OR UPDATE OF first_name, last_name%') = 1) || '; ';
  out := out || 'the mobile may be empty now: ' || ((select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'report_signups'
    and column_name in ('mobile', 'mobile_norm') and is_nullable = 'YES') = 2) || '; ';
  out := out || 'Row Level Security on the two new tables, Tim reads, no one else writes: ' || ((select relrowsecurity from pg_class where oid = 'public.text_log'::regclass)
    and (select relrowsecurity from pg_class where oid = 'public.report_texts'::regclass)
    and (select count(*) from pg_policies where tablename in ('text_log', 'report_texts') and cmd = 'SELECT' and qual like '%is_agent()%') = 2
    and (select count(*) from pg_policies where tablename in ('text_log', 'report_texts')) = 2
    and not has_table_privilege('authenticated', 'public.text_log', 'insert') and not has_table_privilege('authenticated', 'public.report_texts', 'update')
    and not has_table_privilege('anon', 'public.text_log', 'select') and not has_table_privilege('anon', 'public.report_texts', 'select')) || '; ';
  out := out || 'the door''s functions for the service role only; helpers for nobody: ' || (
    has_function_privilege('service_role', 'public.report_public_texts(text, text, jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.report_public_texts(text, text, jsonb)', 'execute')
    and not has_function_privilege('anon', 'public.report_public_texts(text, text, jsonb)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_text_open(text, text)', 'execute') and not has_function_privilege('anon', 'public.report_public_text_open(text, text)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_public_text_open(text, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_run()', 'execute') and not has_function_privilege('authenticated', 'public.report_texts_run()', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_reply(text, text, text, text, text)', 'execute') and not has_function_privilege('anon', 'public.report_texts_reply(text, text, text, text, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_texts_secret()', 'execute') and not has_function_privilege('authenticated', 'public.report_texts_secret()', 'execute')
    and not has_function_privilege('anon', 'public.report_texts_secret()', 'execute')
    and has_function_privilege('service_role', 'public.text_log_result(uuid, text, text, boolean)', 'execute') and not has_function_privilege('authenticated', 'public.text_log_result(uuid, text, text, boolean)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_text_stop(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_text_stop(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.text_stop_number(text, text, text)', 'execute') and not has_function_privilege('anon', 'public.text_stopped(text)', 'execute')
    and has_function_privilege('service_role', 'public.text_log_queue(jsonb)', 'execute') and not has_function_privilege('anon', 'public.text_log_queue(jsonb)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_signup(jsonb, text, boolean, text)', 'execute') and not has_function_privilege('anon', 'public.report_public_signup(jsonb, text, boolean, text)', 'execute')
    and has_function_privilege('service_role', 'public.report_public_report(text, text)', 'execute') and not has_function_privilege('authenticated', 'public.report_public_report(text, text)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_signups(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_proven(uuid)', 'execute') and not has_function_privilege('anon', 'public.report_text_proven(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_queue(uuid, text, text, text, text, timestamptz)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_texts_state(uuid)', 'execute') and not has_function_privilege('anon', 'public.report_text_cap()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_e164(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_text_gsm(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_text_sold(text, jsonb, text, boolean)', 'execute') and not has_function_privilege('anon', 'public.report_text_code()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_texts_hold()', 'execute') and not has_function_privilege('anon', 'public.report_texts_stale_tell()', 'execute')   -- (fourth review)
    and not has_function_privilege('authenticated', 'public.report_texts_stale_tell()', 'execute') and not has_function_privilege('authenticated', 'public.report_text_stop_words(text)', 'execute')) || E';\n';

  -- ── the helpers ──
  out := out || 'NZ mobiles only, in E.164: ' || (public.report_text_e164('021 123 4567') = '+64211234567' and public.report_text_e164('+64 27 1234 5678') = '+642712345678'
    and public.report_text_e164('(029) 9999-9701') = '+642999999701' and public.report_text_e164('020 1234 567') = '+64201234567'
    and public.report_text_e164('03 477 1234') is null and public.report_text_e164('+61 412 345 678') is null and public.report_text_e164('021abc4567') is null
    and public.report_text_e164('021 12') is null and public.report_text_e164('') is null and public.report_text_e164(null) is null) || '; ';
  out := out || 'words made plain for one text (macrons, curly quotes and dashes plain, anything outside the basic set out): ' || (
    public.report_text_gsm(E'M\u0101ori Hill \u2014 \u201Crb\u201D {x} \u20AC') = 'Maori Hill - "rb" x' and public.report_text_gsm('12 Rb Street, $1,000') = '12 Rb Street, $1,000') || '; ';
  ok := true;
  for v_n in 1 .. 20 loop v_x := public.report_text_code(); ok := ok and v_x ~ '^[A-Za-z0-9_-]{12}$'; end loop;
  out := out || 'a code is 12 URL-safe characters: ' || (ok and public.report_text_code() <> public.report_text_code()) || '; ';
  j := (select jsonb_agg(jsonb_build_array(gen_random_uuid(), repeat('Rbtest Longname ', 8), 'Rbvale', current_date, 999999999, null, null, null, null, 0)) from generate_series(1, 5));
  v_body := public.report_text_sold('Rbvale', j, public.report_text_link('abcdefghijkl'), false);
  out := out || 'a text of several sales stays within two parts (306 characters) and still names its sender and the way to stop: ' || (length(v_body) <= 306
    and v_body like '5 more sales in Rbvale: %' and v_body like '% and 3 more. Details: https://packages.dunnerstunner.co.nz/sales-report/?s=abcdefghijkl Tim McGuire, McGuire Real Estate. Reply STOP to end.') || '; ';
  j := jsonb_build_array(jsonb_build_array(gen_random_uuid(), '4 Rbsample Lane', 'Rbvale', current_date, 520000, 3, null, null, null, 0),
    jsonb_build_array(gen_random_uuid(), '8 Rbsample Road', 'Rbvale', current_date, 645000, 3, null, null, 12, 0));
  out := out || 'two sales: the plan''s words: ' || (public.report_text_sold('Rbvale', j, 'L', false) = '2 more sales in Rbvale: 4 Rbsample Lane $520,000; 8 Rbsample Road $645,000. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and public.report_text_sold('Rbvale', j - 0, 'L', false) = 'Just sold in Rbvale: 8 Rbsample Road, $645,000, 12 days on the market. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and public.report_text_sold('Rbvale', '[]', 'L', true) = 'No home has sold in Rbvale in the past year. We''ll text you when one does. Details: L Tim McGuire, McGuire Real Estate. Reply STOP to end.') || E';\n';

  -- ── 1. the sign-up form: names in full, the mobile optional ──
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  ok := true;
  for v_x in select unnest(array['J', 'J.', 'T']) loop
    begin perform public.report_public_signup(jsonb_build_object('first_name', v_x, 'last_name', 'Rbtest', 'email', 'rb-tx-short@example.com', 'stamp', good), 'rb-tx-net-0'); ok := false;
    exception when others then ok := ok and sqlerrm = 'Please write your first and last name in full'; end;
  end loop;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'N.', 'email', 'rb-tx-short@example.com', 'stamp', good), 'rb-tx-net-0'); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please write your first and last name in full'; end;
  begin perform public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmobile', 'email', 'rb-tx-short@example.com', 'mobile', '12', 'stamp', good), 'rb-tx-net-0'); ok := false;
  exception when others then ok := ok and sqlerrm like 'Please check your mobile number%'; end;
  out := out || 'a one-letter name ("J", "J.", "N.") refused in plain words, and a mobile that is sent still checked: ' || (ok and not exists (select 1 from public.report_signups where email = 'rb-tx-short@example.com')) || '; ';
  begin
    insert into public.report_signups (token_hash, first_name, last_name, email, net_hash, via) values (repeat('a', 64), 'J', 'Rbtest', 'rb-tx-table@example.com', repeat('b', 64), 'online');
    out := out || 'THE TABLE TOOK A ONE-LETTER NAME; ';
  exception when check_violation then out := out || 'the table itself refuses a new one-letter name; ';
  end;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Jo', 'last_name', 'Ng', 'email', 'rb-tx-a@example.com', 'stamp', good, 'via', 'online'), 'rb-tx-net-a');
  tka := j->>'token'; sa := (j->>'id')::uuid;
  j2 := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', E'O\u2019Neill', 'email', 'rb-tx-b@example.com', 'mobile', '029 9999 9799', 'stamp', good), 'rb-tx-net-b');
  tkb := j2->>'token'; sb := (j2->>'id')::uuid;
  out := out || '"Jo Ng" and O''Neill pass; no mobile is kept empty (both columns), an old page''s mobile as 068 kept it: ' || (j->>'send' = 'true' and j2->>'send' = 'true'
    and (select mobile is null and mobile_norm is null from public.report_signups where id = sa)
    and (select mobile = '029 9999 9799' and mobile_norm = '02999999799' and last_name = 'O''Neill' from public.report_signups where id = sb)) || '; ';
  -- the first open with no mobile: the person and the lead as 068 makes them, no mobile anywhere
  perform public.report_public_report(tka, 'rb-tx-net-a');
  select lead_id, contact_id into la, ca from public.report_signups where id = sa;
  out := out || 'opened with no mobile: a new person and lead, no number on them, no mobile line: ' || (la is not null and ca is not null
    and not exists (select 1 from public.crm_contact_methods where contact_id = ca and kind in ('mobile', 'phone'))
    and (select position('mobile' in coalesce(said, '')) = 0 from public.leads where id = la)) || E';\n';

  -- ── 2. the off switch ──
  j := public.report_public_report(tka, 'rb-tx-net-a');
  out := out || 'off: the card''s state says off, with the card''s words: ' || (j->'texts'->>'on' = 'false' and j->'texts'->>'state' = 'none'
    and j->'texts'->'ask'->>'heading' = 'Know the moment a home sells near you' and j->'texts'->'ask'->>'button' = 'Text me when a home sells'
    and j->'texts'->'ask'->>'words' = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.') || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  out := out || 'off: the card refuses, nothing kept or queued: ' || (j->>'reason' = 'off' and not exists (select 1 from public.report_texts where signup_id = sa)
    and not exists (select 1 from public.text_log where to_norm = '+642999999701')) || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"call": "true", "mobile": "029 9999 9701"}');
  out := out || 'off: "Ask Tim to call me" keeps the mobile for Tim (not checked), and no text: ' || (j->>'ok' = 'true' and j->>'mobile' = '029 9999 9701' and j->>'checked' = 'false'
    and j->'send' = 'null'::jsonb and (select suburb is null and status = 'waiting' from public.report_texts where signup_id = sa and kind = 'call')
    and not exists (select 1 from public.report_texts where signup_id = sa and kind = 'sold')
    and not exists (select 1 from public.text_log where to_norm = '+642999999701')) || '; ';
  j := public.report_texts_run();
  out := out || 'off: the daily run does nothing: ' || (j->>'on' = 'false' and j->'texts' = '[]'::jsonb) || E';\n';

  -- ── 3. on: the card, the first text and its link ──
  update public.offer_settings set texts_on = true;
  -- (fourth review) a fresh switch-on is held until the replies are read once, cleanly: the card off, the run sends nothing; the first
  -- clean read lifts it
  j := public.report_public_report(tka, 'rb-tx-net-a');
  j2 := public.report_texts_run();
  out := out || '(fourth review) switched on with no clean read of the replies yet: held as stale (the card off, the run sends nothing): ' || coalesce((public.report_texts_hold() = 'stale'
    and j->'texts'->>'on' = 'false' and j2->>'held' = 'true' and j2->>'hold' = 'stale' and j2->'texts' = '[]'::jsonb), false) || '; ';
  j := public.report_texts_replies_state('clean');
  out := out || 'the first clean read lifts it (and keeps when): ' || coalesce((j->>'held' = 'false' and not public.report_texts_held()
    and (select texts_replies_clean_at = now() from public.offer_settings limit 1) and public.report_public_report(tka, 'rb-tx-net-a')->'texts'->>'on' = 'true'), false) || '; ';
  -- the switch-on's stale email (handed over once by the run above) let go, so the stale checks in 5c start from nothing
  update public.offer_settings set texts_stale_told_at = null;
  -- invented sales, in the Sales library three hours ago (so a run below counts only the ones it adds later)
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 3, 612000, 'other', '21 Rbexample Street', 24, now() - interval '3 hours'),
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 40, 500000, 'other', '22 Rbexample Street', null, now() - interval '3 hours'),
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 5, 700000, 'other', '1 Rbhill Road', 10, now() - interval '3 hours'),
    ('Rbdale', (now() at time zone 'Pacific/Auckland')::date - 50, 710000, 'other', '2 Rbdale Road', 30, now() - interval '3 hours');
  delete from public.report_cache;
  ok := true;
  begin perform public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbnowhere", "mobile": "029 9999 9701"}'); ok := false;
  exception when others then ok := ok and sqlerrm = 'Please choose a suburb from the list'; end;
  begin perform public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "03 477 0000"}'); ok := false;
  exception when others then ok := ok and sqlerrm like 'Please check your mobile number (a New Zealand mobile%'; end;
  j := public.report_public_texts('not-a-token', 'rb-tx-net-a', '{"suburb": "Rbvale"}');
  out := out || 'a suburb not in the report, a landline and a link that isn''t live refused: ' || (ok and j->>'reason' = 'closed') || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  v_body := j->'send'->>'body'; v_code := substring(v_body from '\?s=([A-Za-z0-9_-]{12}) ');
  select * into v_q from public.report_texts where signup_id = sa and kind = 'sold';
  out := out || 'asked: waiting, the consent''s exact words and time kept, the first text queued at once with the latest sale: ' || (j->>'ok' = 'true' and j->'texts'->>'state' = 'waiting'
    and v_q.status = 'waiting' and v_q.suburb = 'Rbvale' and v_q.mobile_e164 = '+642999999701' and v_q.consent_at is not null
    and v_q.consent_words = 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.'
    and j->'send'->>'to' = '+642999999701' and v_body like 'Just sold in Rbvale: 21 Rbexample Street, $612,000, 24 days on the market. Details: https://packages.dunnerstunner.co.nz/sales-report/?s=% Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and length(v_body) <= 306) || '; ';
  select * into v_r from public.text_log where id = (j->'send'->>'log_id')::uuid;
  out := out || 'the log: queued, the code kept only as its SHA-256, never the code itself (not in the log''s words, which show it masked, nor the request): ' || (v_r.status = 'queued' and v_r.purpose = 'report_first' and v_r.ref_kind = 'report_texts'
    and v_r.ref_id = v_q.id and v_r.code_hash = encode(extensions.digest(v_code, 'sha256'), 'hex')
    and v_r.body = replace(v_body, '?s=' || v_code, '?s=…') and v_r.body like '%/sales-report/?s=… Tim McGuire, McGuire Real Estate. Reply STOP to end.'
    and not exists (select 1 from public.text_log x where position(v_code in to_jsonb(x)::text) > 0)
    and not exists (select 1 from public.report_texts x where position(v_code in to_jsonb(x)::text) > 0)) || '; ';
  perform public.text_log_result(v_r.id, 'rb-mm-1', null);
  out := out || 'sent: the log marked with the provider''s id, the request''s last text noted: ' || ((select status = 'sent' and provider_id = 'rb-mm-1' and sent_at is not null from public.text_log where id = v_r.id)
    and (select last_text_at is not null from public.report_texts where id = v_q.id)) || '; ';
  -- a change of suburb (the third request today: the call above, the ask, this one), then a fourth
  j2 := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbhill"}');
  out := out || 'a change of suburb alone: kept, no new text: ' || (j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb
    and (select suburb = 'Rbhill' and status = 'waiting' from public.report_texts where id = v_q.id)
    and (select count(*) from public.text_log where ref_id = v_q.id) = 1) || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale"}');
  out := out || 'three requests a sign-up a day: the fourth refused: ' || (j->>'reason' = 'too_many_texts') || '; ';
  -- a code that isn't live, and the right one
  j := public.report_public_text_open('AAAAAAAAAAAA', 'rb-tx-net-c');
  j2 := public.report_public_text_open('not a code', 'rb-tx-net-c');
  out := out || 'a code that isn''t live, or isn''t a code: closed: ' || (j->>'reason' = 'closed' and j2->>'reason' = 'closed') || '; ';
  j := public.report_public_text_open(v_code, 'rb-tx-net-c');
  select * into v_q from public.report_texts where id = v_q.id;
  out := out || 'the code opens their report (their own link) and checks the number: ' || (j->>'ok' = 'true' and j->>'token' = tka and v_q.status = 'checked' and v_q.checked_at is not null
    and v_q.proven_at is not null) || '; ';
  out := out || 'checked: the proven mobile on the sign-up and on the NEW person this sign-up made: ' || ((select mobile = '029 9999 9701' and mobile_norm = '02999999701' from public.report_signups where id = sa)
    and exists (select 1 from public.crm_contact_methods where contact_id = ca and kind = 'mobile' and value_norm = '02999999701')) || '; ';
  j := public.report_public_report(tka, 'rb-tx-net-a');
  out := out || 'the card now says on, for its suburb: ' || (j->'texts'->>'state' = 'on' and j->'texts'->>'suburb' = 'Rbhill' and j->'texts'->>'checked' = 'true' and j->'texts'->>'on' = 'true') || '; ';
  -- a code older than 30 days stops working
  update public.text_log set created_at = now() - interval '31 days' where id = v_r.id;
  j := public.report_public_text_open(v_code, 'rb-tx-net-c');
  out := out || 'after 30 days the code is closed: ' || (j->>'reason' = 'closed') || E';\n';

  -- ── 3b. (review) a sign-up from before 071 with a one-letter name keeps working ──
  ok := true;
  begin
    j := public.report_public_report(tko, 'rb-tx-net-o');
    ok := ok and j->>'ok' = 'true';
    j := public.report_public_more(tko, 'rb-tx-net-o', '{"timing": "soon"}');
    ok := ok and j->>'ok' = 'true';
    j := public.report_public_texts(tko, 'rb-tx-net-o', '{"suburb": "Rbvale", "mobile": "029 9999 9791"}');
    v_code3 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
    perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-old', null);
    j := public.report_public_text_open(v_code3, 'rb-tx-net-o');
    ok := ok and j->>'token' = tko and (select proven_at is not null and status = 'checked' from public.report_texts where signup_id = so_ and kind = 'sold')
      and (select mobile = '029 9999 9791' and first_name = 'J' from public.report_signups where id = so_);
    perform set_config('request.jwt.claims', agent, true);
    j := public.agent_report_relab_fill(so_, '[]');   -- Tim's own update of the row
    perform set_config('request.jwt.claims', '', true);
    ok := ok and j->>'state' = 'none';
    update public.report_signups set first_name = first_name, tag = 'rb-old' where id = so_;   -- a name named in an update, not changed
  exception when others then ok := false; out := out || 'AN OLD ONE-LETTER SIGN-UP FAILED: ' || sqlerrm || '; ';
  end;
  out := out || 'an old sign-up with a one-letter name: opened, "more", texts and its mobile checked, Tim''s own update, all still work: ' || ok || '; ';
  begin
    update public.report_signups set first_name = 'K' where id = so_;
    out := out || 'A NAME CHANGED TO ONE LETTER WAS TAKEN; ';
  exception when check_violation then out := out || 'but a name changed to one letter is refused: ' || (sqlerrm = 'Please write your first and last name in full') || E';\n';
  end;

  -- ── 3c. (review) "Ask Tim to call me" with a mobile: counted in the 3 a day, never a second text to the same unchecked number; a code
  -- opens only while its number is the request's; a timeout is unknown, never sent again ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Callme', 'email', 'rb-tx-f@example.com', 'stamp', good), 'rb-tx-net-g');
  tkf := j->>'token'; sf := (j->>'id')::uuid;
  perform public.report_public_report(tkf, 'rb-tx-net-g');
  j := public.report_public_texts(tkf, 'rb-tx-net-g', '{"call": "true", "mobile": "029 9999 9781"}');
  out := out || 'the call text names Tim McGuire, McGuire Real Estate, and the words under the field are kept with the call: ' || (
    j->'send'->>'body' like 'Thanks Rbtest. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: https://packages.dunnerstunner.co.nz/sales-report/?s=% Reply STOP to end.'
    and length(j->'send'->>'body') <= 306
    and (select call_words = 'We''ll text you to confirm. Reply STOP to end.' and call_words_at is not null from public.report_texts where signup_id = sf and kind = 'call')
    and not exists (select 1 from public.report_texts where signup_id = sf and kind = 'sold')
    and public.report_texts_ask()->>'call_words' = 'We''ll text you to confirm. Reply STOP to end.') || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-c1', null);
  update public.text_log set created_at = now() - interval '2 days' where provider_id = 'rb-mm-c1';   -- as if two days ago
  j := public.report_public_texts(tkf, 'rb-tx-net-g', '{"call": "true", "mobile": "029 9999 9781"}');
  out := out || 'the same unchecked number asked again days later: never a second text: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb
    and (select count(*) from public.text_log where to_norm = '+642999999781') = 1) || '; ';
  j := public.report_public_texts(tkf, 'rb-tx-net-g', '{"call": "true", "mobile": "029 9999 9782"}');   -- the third today: a text
  v_code3 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-c2', null);
  j2 := public.report_public_texts(tkf, 'rb-tx-net-g', '{"call": "true", "mobile": "029 9999 9783"}');   -- the fourth today
  out := out || 'calls with a mobile count in the 3 a day: the fourth keeps its number for Tim but sends no text, and the card is refused: ' || (j->'send'->>'to' = '+642999999782'
    and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and j2->>'mobile' = '029 9999 9783' and not exists (select 1 from public.text_log where to_norm = '+642999999783')
    and public.report_public_texts(tkf, 'rb-tx-net-g', '{"suburb": "Rbvale", "mobile": "029 9999 9783"}')->>'reason' = 'too_many_texts') || '; ';
  j := public.report_public_text_open(v_code3, 'rb-tx-net-g');
  out := out || 'a code whose number is no longer the request''s: like an expired code, no token, nothing checked: ' || (j->>'ok' = 'false' and j->>'reason' = 'closed' and not (j ? 'token')
    and (select status = 'waiting' and checked_at is null from public.report_texts where signup_id = sf and kind = 'call')) || '; ';
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sf::text;   -- a new day for this sign-up
  j := public.report_public_texts(tkf, 'rb-tx-net-g', '{"suburb": "Rbvale", "mobile": "029 9999 9784"}');
  v_code3 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'No answer from MessageMedia within 15 seconds: the text may still arrive', true);
  select * into v_r from public.text_log where id = (j->'send'->>'log_id')::uuid;
  j2 := public.report_public_texts(tkf, 'rb-tx-net-g', '{"suburb": "Rbvale", "mobile": "029 9999 9784"}');
  out := out || 'a timeout is unknown, not failed, and the first text is not sent again: ' || (v_r.status = 'unknown' and v_r.sent_at is null
    and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and (select count(*) from public.text_log where to_norm = '+642999999784') = 1) || '; ';
  update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page' where signup_id = sf and kind = 'sold';
  j := public.report_public_text_open(v_code3, 'rb-tx-net-g');
  update public.report_texts set status = 'waiting', stopped_at = null, stop_how = null where signup_id = sf and kind = 'sold';
  j2 := public.report_public_text_open(v_code3, 'rb-tx-net-g');
  out := out || 'a code on a stopped request is like an expired one; once not stopped, the unknown text''s code opens and checks: ' || (j->>'reason' = 'closed' and j2->>'token' = tkf
    and (select status = 'checked' from public.report_texts where signup_id = sf and kind = 'sold')) || E';\n';

  -- ── 3d. (second review) "Ask Tim to call me" is kept apart from the sold texts: A checked, stopped on the card, a call with B, and
  -- B's link opened: the card stays stopped (still A), B is checked for Tim only, and the daily run (section 5) sends nothing to B ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Apart', 'email', 'rb-tx-h@example.com', 'stamp', good), 'rb-tx-net-n');
  tkh := j->>'token'; sh := (j->>'id')::uuid;
  perform public.report_public_report(tkh, 'rb-tx-net-n');
  j := public.report_public_texts(tkh, 'rb-tx-net-n', '{"suburb": "Rbvale", "mobile": "029 9999 9751"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-h1', null);
  perform public.report_public_text_open(v_code, 'rb-tx-net-n');
  j := public.report_public_texts(tkh, 'rb-tx-net-n', '{"stop": "true"}');
  ok := j->'texts'->>'state' = 'stopped';
  j := public.report_public_texts(tkh, 'rb-tx-net-n', '{"call": "true", "mobile": "029 9999 9752"}');
  v_code2 := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  ok := ok and j->'send'->>'to' = '+642999999752' and j->>'checked' = 'false'
    and (select ref_id from public.text_log where id = (j->'send'->>'log_id')::uuid) = (select id from public.report_texts where signup_id = sh and kind = 'call')
    and (select status = 'stopped' and mobile_e164 = '+642999999751' from public.report_texts where signup_id = sh and kind = 'sold');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-h2', null);
  j2 := public.report_public_text_open(v_code2, 'rb-tx-net-n');
  j := public.report_public_report(tkh, 'rb-tx-net-n');
  out := out || 'a call with a new number never touches the sold request: its own row and text; B''s link checks B for Tim only, the card still stopped on A: ' || (ok
    and j2->>'token' = tkh
    and (select status = 'stopped' and stop_how = 'page' and mobile_e164 = '+642999999751' and checked_at is not null and pending_to is null from public.report_texts where signup_id = sh and kind = 'sold')
    and (select status = 'checked' and mobile_e164 = '+642999999752' and checked_at is not null from public.report_texts where signup_id = sh and kind = 'call')
    and j->'texts'->>'state' = 'stopped' and j->'texts'->>'mobile' = '029 9999 9751' and j->'texts'->>'checked' = 'false'
    and j->'texts'->>'call_checked' = 'true' and j->'texts'->>'call_mobile' = '029 9999 9752') || '; ';
  j := public.report_public_texts(tkh, 'rb-tx-net-n', '{"call": "true"}');
  j2 := public.report_public_texts(tkh, 'rb-tx-net-n', '{"call": "true", "mobile": "029 9999 9752"}');
  out := out || 'then the call says checked for Tim''s email, with no text: ' || (j->>'checked' = 'true' and j->>'mobile' = '029 9999 9752' and j->'send' = 'null'::jsonb
    and j2->>'checked' = 'true' and j2->'send' = 'null'::jsonb and (select count(*) from public.text_log where to_norm = '+642999999752') = 1) || E';\n';

  -- ── 3e. (second review) a request never sends a second first text to a number it has already texted: A, B, then A again on later
  -- days (and B, A once more): one text to A, one to B; "already texted"; A's first link works again; a stop and the same checked number:
  -- on at once, no text ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Backagain', 'email', 'rb-tx-i@example.com', 'stamp', good), 'rb-tx-net-m');
  tkg := j->>'token'; sg := (j->>'id')::uuid;
  perform public.report_public_report(tkg, 'rb-tx-net-m');
  j := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbvale", "mobile": "029 9999 9761"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-g1', null);
  select id into v_req from public.report_texts where signup_id = sg and kind = 'sold';
  update public.text_log set created_at = created_at - interval '1 day' where ref_id = v_req;   -- a day later
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sg::text;
  j := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbvale", "mobile": "029 9999 9762"}');
  ok := j->'send'->>'to' = '+642999999762';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-g2', null);
  update public.text_log set created_at = created_at - interval '1 day' where ref_id = v_req;   -- another day later
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sg::text;
  j := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbvale", "mobile": "029 9999 9761"}');
  out := out || 'A, B, then A again days later: no second text to A; A taken back, waiting, "already texted", with no "texted today" refusal: ' || (ok and j->>'ok' = 'true'
    and j->'send' = 'null'::jsonb and j->>'already_texted' = 'true' and j->'texts'->>'state' = 'waiting' and j->'texts'->>'texted' = 'true' and j->'texts'->>'mobile' = '029 9999 9761'
    and (select mobile_e164 = '+642999999761' and status = 'waiting' and checked_at is null from public.report_texts where id = v_req)) || '; ';
  j := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbvale", "mobile": "029 9999 9762"}');
  j2 := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbvale", "mobile": "029 9999 9761"}');
  out := out || 'and B and A once more: still exactly one text to each: ' || (j->'send' = 'null'::jsonb and j->>'already_texted' = 'true' and j2->'send' = 'null'::jsonb
    and (select count(*) from public.text_log where to_norm = '+642999999761') = 1 and (select count(*) from public.text_log where to_norm = '+642999999762') = 1) || '; ';
  j := public.report_public_text_open(v_code, 'rb-tx-net-m');
  out := out || 'the link in A''s one text turns it on: ' || (j->>'token' = tkg and (select status = 'checked' and mobile_e164 = '+642999999761' from public.report_texts where id = v_req)) || '; ';
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sg::text;
  perform public.report_public_texts(tkg, 'rb-tx-net-m', '{"stop": "true"}');
  j := public.report_public_texts(tkg, 'rb-tx-net-m', '{"suburb": "Rbhill", "mobile": "029 9999 9761"}');
  out := out || 'stopped, then asked again with the same checked number: on at once, no second text: ' || (j->>'ok' = 'true' and j->'send' = 'null'::jsonb
    and j->>'already_texted' = 'false' and j->'texts'->>'state' = 'on' and j->'texts'->>'suburb' = 'Rbhill'
    and (select count(*) from public.text_log where to_norm = '+642999999761') = 1) || E';\n';

  -- ── 3f. (second review) a checked mobile that differs from the old form's: the old one kept as a line in the lead's words ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Oldform', 'email', 'rb-tx-j@example.com', 'mobile', '029 9999 9771', 'stamp', good), 'rb-tx-net-p');
  tki := j->>'token'; si := (j->>'id')::uuid;
  perform public.report_public_report(tki, 'rb-tx-net-p');
  j := public.report_public_texts(tki, 'rb-tx-net-p', '{"suburb": "Rbvale", "mobile": "029 9999 9772"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-i1', null);
  perform public.report_public_text_open(v_code, 'rb-tx-net-p');
  perform public.report_text_proven((select id from public.report_texts where signup_id = si and kind = 'sold'));   -- a second try writes nothing more
  out := out || 'the old form''s different mobile kept once as "Earlier mobile on the form" in the lead''s words, then the checked one on the sign-up: ' || (
    (select (length(said) - length(replace(said, 'Earlier mobile on the form: 029 9999 9771.', ''))) / length('Earlier mobile on the form: 029 9999 9771.') = 1
       from public.leads where id = (select lead_id from public.report_signups where id = si))
    and (select mobile = '029 9999 9772' and mobile_norm = '02999999772' from public.report_signups where id = si)) || E';\n';

  -- ── 3f2. (fourth review) the "Earlier mobile" line would not fit whole in the lead's words (4000 characters): not written cut short;
  -- the sign-up keeps the old form's mobile, the checked one stays on the request ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Fullwords', 'email', 'rb-tx-o@example.com', 'mobile', '029 9999 9711', 'stamp', good), 'rb-tx-net-u');
  tkn := j->>'token'; sn := (j->>'id')::uuid;
  perform public.report_public_report(tkn, 'rb-tx-net-u');
  update public.leads set said = rpad('Rbtest notes.', 3985, ' Rbtest notes.') where id = (select lead_id from public.report_signups where id = sn);
  j := public.report_public_texts(tkn, 'rb-tx-net-u', '{"suburb": "Rbvale", "mobile": "029 9999 9712"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-n1', null);
  j := public.report_public_text_open(v_code, 'rb-tx-net-u');
  select said into v_said from public.leads where id = (select lead_id from public.report_signups where id = sn);
  out := out || '(fourth review) the "Earlier mobile" line that would not fit whole: not written, the sign-up keeps the old form''s mobile, the checked one on the request: ' || coalesce((
    j->>'token' = tkn and length(v_said) <= 4000 and position('Earlier mobile' in v_said) = 0 and position('029 9999 9711' in v_said) = 0
    and (select mobile = '029 9999 9711' and mobile_norm = '02999999711' from public.report_signups where id = sn)
    and (select status = 'checked' and proven_at is not null and mobile = '029 9999 9712' from public.report_texts where signup_id = sn and kind = 'sold')), false) || E';\n';

  -- ── 3g. (third review) a first text whose link has expired (over 30 days) and was never opened, even one that timed out (unknown) and
  -- may never have arrived: one new first text may go. Within 30 days A, B, A is still held back. A number this sign-up has proven (any of
  -- its text links opened) is on at once with no text, whatever happened between ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Expired', 'email', 'rb-tx-k@example.com', 'stamp', good), 'rb-tx-net-q');
  tkj := j->>'token'; sj := (j->>'id')::uuid;
  perform public.report_public_report(tkj, 'rb-tx-net-q');
  j := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9741"}');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'No answer from MessageMedia within 15 seconds: the text may still arrive', true);
  select id into v_req from public.report_texts where signup_id = sj and kind = 'sold';
  j := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9741"}');
  out := out || 'within 30 days the same number again: no second first text: ' || coalesce((j->'send' = 'null'::jsonb and (select count(*) from public.text_log where to_norm = '+642999999741') = 1), false) || '; ';
  update public.text_log set created_at = created_at - interval '31 days' where ref_id = v_req;   -- its link has expired
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sj::text;
  j := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9741"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || 'the first text over 30 days old (unknown, never opened): one new first text to that number: ' || coalesce((j->'send'->>'to' = '+642999999741' and j->>'already_texted' = 'false'
    and j->'texts'->>'state' = 'waiting' and (select count(*) from public.text_log where to_norm = '+642999999741') = 2), false) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-k2', null);
  j := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9742"}');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-k3', null);
  j2 := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9741"}');
  out := out || 'then B, then A again inside 30 days: A held back ("already texted"), still two texts to A ever: ' || coalesce((j->'send'->>'to' = '+642999999742' and j2->'send' = 'null'::jsonb
    and j2->>'already_texted' = 'true' and (select count(*) from public.text_log where to_norm = '+642999999741') = 2), false) || '; ';
  j := public.report_public_text_open(v_code, 'rb-tx-net-q');
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sj::text;
  j := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9742"}');
  j2 := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbhill", "mobile": "029 9999 9741"}');
  out := out || 'A''s new link opened (A proven), then B, then A: on at once, no text, its opening kept on the text for good: ' || coalesce((j->'send' = 'null'::jsonb and j->>'already_texted' = 'true'
    and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and j2->>'already_texted' = 'false' and j2->'texts'->>'state' = 'on' and j2->'texts'->>'suburb' = 'Rbhill'
    and (select status = 'checked' and checked_at is not null and mobile_e164 = '+642999999741' from public.report_texts where id = v_req)
    and (select count(*) from public.text_log where to_norm = '+642999999741' and opened_at is not null) = 1
    and (select count(*) from public.text_log where to_norm = '+642999999741') = 2 and (select count(*) from public.text_log where to_norm = '+642999999742') = 1), false) || '; ';
  -- a number proven by their call text's link: the card turns it on at once, no text
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Callfirst', 'email', 'rb-tx-l@example.com', 'stamp', good), 'rb-tx-net-r');
  tkk := j->>'token'; sk := (j->>'id')::uuid;
  perform public.report_public_report(tkk, 'rb-tx-net-r');
  j := public.report_public_texts(tkk, 'rb-tx-net-r', '{"call": "true", "mobile": "029 9999 9745"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-l1', null);
  perform public.report_public_text_open(v_code, 'rb-tx-net-r');
  j := public.report_public_texts(tkk, 'rb-tx-net-r', '{"suburb": "Rbvale", "mobile": "029 9999 9745"}');
  out := out || 'a number proven by their call text''s link: the card turns sold texts on at once (their tap is the yes), no text: ' || coalesce((j->>'ok' = 'true' and j->'send' = 'null'::jsonb
    and j->'texts'->>'state' = 'on' and (select status = 'checked' and consent_at is not null from public.report_texts where signup_id = sk and kind = 'sold')
    and (select count(*) from public.text_log where to_norm = '+642999999745') = 1), false) || E';\n';

  -- ── 3h. (third review) the words under the call's field are kept only with a call text that is queued: none when the door's texting
  -- secrets are missing (ready false), and let go when the call text fails ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Callwords', 'email', 'rb-tx-m@example.com', 'stamp', good), 'rb-tx-net-s');
  tkl := j->>'token'; sl := (j->>'id')::uuid;
  perform public.report_public_report(tkl, 'rb-tx-net-s');
  j := public.report_public_texts(tkl, 'rb-tx-net-s', '{"call": "true", "mobile": "029 9999 9746", "ready": "false"}');
  out := out || 'texting not set up at the door: the call keeps its mobile, no text, no words kept: ' || coalesce((j->>'ok' = 'true' and j->'send' = 'null'::jsonb and j->>'mobile' = '029 9999 9746'
    and (select call_words is null and call_words_at is null from public.report_texts where signup_id = sl and kind = 'call')
    and not exists (select 1 from public.text_log where to_norm = '+642999999746')), false) || '; ';
  j := public.report_public_texts(tkl, 'rb-tx-net-s', '{"call": "true", "mobile": "029 9999 9747", "ready": "true"}');
  ok := j->'send'->>'to' = '+642999999747' and (select call_words is not null from public.report_texts where signup_id = sl and kind = 'call');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'MessageMedia said 500');
  out := out || 'a call text queued keeps the words; once it fails they are let go: ' || coalesce((ok and (select call_words is null and call_words_at is null from public.report_texts where signup_id = sl and kind = 'call')), false) || E';\n';

  -- ── 3i. (third review) a sign-up with no lead or person (Tim took the lead away): the old form's different mobile is never lost; the
  -- sign-up keeps it, and the checked one is on the request ──
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Nolead', 'email', 'rb-tx-n@example.com', 'mobile', '029 9999 9731', 'stamp', good), 'rb-tx-net-t');
  tkm := j->>'token'; sm := (j->>'id')::uuid;
  perform public.report_public_report(tkm, 'rb-tx-net-t');
  update public.report_signups set lead_id = null, contact_id = null where id = sm;
  j := public.report_public_texts(tkm, 'rb-tx-net-t', '{"suburb": "Rbvale", "mobile": "029 9999 9732"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-n1', null);
  j := public.report_public_text_open(v_code, 'rb-tx-net-t');
  out := out || 'no lead or person: checked and written, but the old form''s mobile stays on the sign-up (nothing lost): ' || coalesce((j->>'token' = tkm
    and (select status = 'checked' and proven_at is not null and mobile = '029 9999 9732' from public.report_texts where signup_id = sm and kind = 'sold')
    and (select mobile = '029 9999 9731' and mobile_norm = '02999999731' from public.report_signups where id = sm)), false) || E';\n';

  -- ── 4. the proven mobile never goes onto someone else's record ──
  -- someone already on record with this email (joined by the proven email): a line in the lead's words, nothing on their record
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Known', 'Rbtest Known', 'contact', 'unknown') returning id into v_c1;
  perform public.lead_method(v_c1, 'email', 'rb-tx-c@example.com', null, 'given', null, null);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Known', 'email', 'rb-tx-c@example.com', 'stamp', good), 'rb-tx-net-d');
  tkc := j->>'token'; sc := (j->>'id')::uuid;
  perform public.report_public_report(tkc, 'rb-tx-net-d');
  select lead_id, contact_id into lc, cc from public.report_signups where id = sc;
  j := public.report_public_texts(tkc, 'rb-tx-net-d', '{"suburb": "Rbvale", "mobile": "029 9999 9703"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-2', null);
  perform public.report_public_text_open(v_code, 'rb-tx-net-d');
  out := out || 'joined by email: the number is checked, but only a line in the lead''s words, never on their record: ' || (cc = v_c1
    and (select status = 'checked' from public.report_texts where signup_id = sc)
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c1 and kind in ('mobile', 'phone'))
    and (select said like '%Gave and checked the mobile 029 9999 9703 by text.%' from public.leads where id = lc)
    and (select mobile = '029 9999 9703' from public.report_signups where id = sc)) || '; ';
  -- a new person whose proven number someone else on record has: the number on the new person, and the "Same person?" question (061)
  insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbtest Other', 'Rbtest Other', 'contact', 'unknown') returning id into v_c2;
  perform public.lead_method(v_c2, 'phone', '029 9999 9704', null, 'given', null, null);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Newone', 'email', 'rb-tx-d@example.com', 'stamp', good), 'rb-tx-net-e');
  tkd := j->>'token'; sd := (j->>'id')::uuid;
  perform public.report_public_report(tkd, 'rb-tx-net-e');
  select lead_id into v_lid from public.report_signups where id = sd;
  out := out || 'before the check, no question on the new person''s lead: ' || (not exists (select 1 from public.person_links where source = 'lead' and source_id = v_lid and doubt is not null)) || '; ';
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true", "mobile": "029 9999 9704"}');
  v_code := substring(j->'send'->>'body' from '\?s=([A-Za-z0-9_-]{12}) ');
  out := out || '"Ask Tim to call me" with a mobile: one text, "Thanks <first name>. Tim McGuire will call you on this number soon.", with the link: ' || (j->>'checked' = 'false'
    and j->'send'->>'body' like 'Thanks Rbtest. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: https://packages.dunnerstunner.co.nz/sales-report/?s=% Reply STOP to end.'
    and (select suburb is null from public.report_texts where signup_id = sd and kind = 'call') and not exists (select 1 from public.report_texts where signup_id = sd and kind = 'sold')) || '; ';
  perform public.text_log_result((j->'send'->>'log_id')::uuid, 'rb-mm-3', null);
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true", "mobile": "029 9999 9704"}');
  out := out || 'asked again before it is checked: no second text that day: ' || (j->'send' = 'null'::jsonb and (select count(*) from public.text_log where to_norm = '+642999999704') = 1) || '; ';
  perform public.report_public_text_open(v_code, 'rb-tx-net-e');
  out := out || 'checked from the call text: the number on the new person, and "Same person?" against the record that has it: ' || (
    exists (select 1 from public.crm_contact_methods m join public.report_signups s on s.contact_id = m.contact_id where s.id = sd and m.kind = 'mobile' and m.value_norm = '02999999704')
    and exists (select 1 from public.person_links where source = 'lead' and source_id = v_lid and doubt_contact_id = v_c2 and doubt like 'Same number as Rbtest Other%')
    and not exists (select 1 from public.crm_contact_methods where contact_id = v_c2 and kind = 'email')) || '; ';
  j := public.report_public_texts(tkd, 'rb-tx-net-e', '{"call": "true"}');
  out := out || 'once checked, the call says so for Tim''s email: ' || (j->>'checked' = 'true' and j->>'mobile' = '029 9999 9704' and j->'send' = 'null'::jsonb) || E';\n';

  -- ── 5. the daily run ──
  -- a waiting request over 7 days old becomes unchecked; Tim's rows busy at the check: written by the run
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Waiting', 'email', 'rb-tx-e@example.com', 'stamp', good), 'rb-tx-net-f');
  tke := j->>'token'; se := (j->>'id')::uuid;
  perform public.report_public_report(tke, 'rb-tx-net-f');
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  perform public.text_log_result((j->'send'->>'log_id')::uuid, null, 'Texting is not set up');
  out := out || 'a failed send: the log says why: ' || ((select status = 'failed' and error = 'Texting is not set up' from public.text_log where id = (j->'send'->>'log_id')::uuid)) || '; ';
  j := public.report_public_report(tke, 'rb-tx-net-f');
  out := out || '(second review) and the card''s state says no text has gone to that number (the page offers the form again): ' || (j->'texts'->>'state' = 'waiting' and j->'texts'->>'texted' = 'false') || '; ';
  j2 := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9705"}');
  out := out || 'asked again after the first text failed: it goes again; once it has gone, not again: ' || (j2->'send'->>'body' like 'Just sold in Rbvale:%' and j->>'ok' = 'true' and j->'send' = 'null'::jsonb
    and j2->'texts'->>'texted' = 'true' and j->>'already_texted' = 'false') || '; ';
  perform public.text_log_result((j2->'send'->>'log_id')::uuid, 'rb-mm-4', null);
  update public.report_texts set asked_at = now() - interval '8 days' where signup_id = se;
  update public.report_texts set proven_at = null where signup_id = sc;   -- as if Tim's rows were busy at the check: the run writes it
  -- the checked request on sa (Rbhill): new sales reached the library since its last text
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id = sa and kind = 'sold';
  insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 1, 640000, 'other', '4 Rbsample Lane', 12, now() - interval '30 minutes'),
    ('Rbhill', (now() at time zone 'Pacific/Auckland')::date - 2, 645000, 'other', '8 Rbsample Road', 9, now() - interval '30 minutes'),
    ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 2, 655000, 'other', '9 Rbsample Road', 9, now() - interval '30 minutes');
  delete from public.report_cache;
  -- the request on sc (Rbvale, checked): it gets only its suburb's new sale
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id = sc;
  -- (review) a second sign-up with the same checked number and suburb (Rbvale, 029 9999 9703): one daily text a number a day
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Twin', 'email', 'rb-tx-g@example.com', 'stamp', good), 'rb-tx-net-h');
  insert into public.report_texts (signup_id, suburb, mobile, mobile_e164, status, consent_words, consent_at, checked_at, proven_at, seen_to, last_text_at)
  values ((j->>'id')::uuid, 'Rbvale', '029 9999 9703', '+642999999703', 'checked', 'Rb words', now(), now(), now(), now() - interval '2 hours', now() - interval '1 day') returning id into v_l1;
  update public.report_texts set seen_to = now() - interval '2 hours', last_text_at = now() - interval '1 day' where signup_id = sh;   -- (second review) due, if it weren't stopped
  j := public.report_texts_run();
  out := out || '(second review) nothing to the stopped request''s A or the call''s checked B: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999751', '+642999999752'))
    and (select status = 'stopped' from public.report_texts where signup_id = sh and kind = 'sold')) || '; ';
  out := out || 'the run: on, the waiting one over 7 days now unchecked: ' || (j->>'on' = 'true' and (select status = 'unchecked' from public.report_texts where signup_id = se)) || '; ';
  out := out || 'a checked number whose writes were busy: written by the run, the line in the lead''s words once only: ' || ((j->>'proven')::int >= 1   -- (third review) with the numbers turned on at once as proven (3g)
    and (select proven_at is not null from public.report_texts where signup_id = sc)
    and (select (length(said) - length(replace(said, 'Gave and checked the mobile 029 9999 9703 by text.', ''))) / length('Gave and checked the mobile 029 9999 9703 by text.') = 1 from public.leads where id = lc)) || '; ';
  out := out || 'two new sales in Rbhill since its last text (by when they reached the library): one text, "2 more sales": ' || (
    (select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999701') = 1
    and exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999701' and e->>'body' like '2 more sales in Rbhill: 4 Rbsample Lane $640,000; 8 Rbsample Road $645,000. Details: %')) || '; ';
  out := out || 'one new sale in Rbvale: "Just sold in": ' || (exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999703'
    and e->>'body' like 'Just sold in Rbvale: 9 Rbsample Road, $655,000, 9 days on the market. Details: %')) || '; ';
  out := out || 'nothing to the unchecked, waiting or call-only ones: ' || (not exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999705', '+642999999704'))) || '; ';
  out := out || 'two requests with the same number and suburb: one daily text to that number, the other''s mark moved on: ' || ((select count(*) from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999703') = 1
    and (select count(*) from public.report_texts where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 1) || '; ';
  -- (review) the text to 701 timed out (unknown); the others went
  for v_r in select e from jsonb_array_elements(j->'texts') e loop
    perform public.text_log_result(((v_r.e)->>'log_id')::uuid, case when (v_r.e)->>'to' = '+642999999701' then null else 'rb-mm-run' end,
      case when (v_r.e)->>'to' = '+642999999701' then 'No answer from MessageMedia within 15 seconds: the text may still arrive' end, (v_r.e)->>'to' = '+642999999701');
  end loop;
  out := out || 'then both requests with that number moved on: ' || ((select count(*) from public.report_texts where mobile_e164 = '+642999999703' and pending_to is null and seen_to > now() - interval '2 hours') = 2) || '; ';
  j2 := public.report_texts_run();
  out := out || 'at most one text a request a day: the second run sends nothing: ' || (j2->'texts' = '[]'::jsonb) || '; ';
  out := out || 'a daily text that timed out is unknown, and its library mark moved on as if it went: ' || ((select seen_to > now() - interval '2 hours' and pending_to is null and last_text_at is not null from public.report_texts where signup_id = sa and kind = 'sold')
    and exists (select 1 from public.text_log where to_norm = '+642999999701' and purpose = 'report_sold' and status = 'unknown' and sent_at is null)) || '; ';
  -- the next day: the unknown text is not sent again; a text still queued after an hour (no answer came) is unknown, its mark moved on
  update public.report_texts set last_text_at = now() - interval '1 day' where signup_id = sa and kind = 'sold';
  update public.text_log set created_at = created_at - interval '1 day' where to_norm = '+642999999701' and purpose = 'report_sold';
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, status, created_at)
  values ('+642999999784', 'Rb lost', 'report_sold', 'report_texts', (select id from public.report_texts where signup_id = sf and kind = 'sold'), 'queued', now() - interval '2 hours') returning id into v_lid;
  update public.report_texts set pending_to = now() - interval '90 minutes' where signup_id = sf and kind = 'sold';
  j2 := public.report_texts_run();
  out := out || 'the next day: the unknown text is not sent again; one left queued over an hour is unknown, never sent again, its mark moved on: ' || (
    not exists (select 1 from jsonb_array_elements(j2->'texts') e where e->>'to' in ('+642999999701', '+642999999784'))
    and (select status = 'unknown' from public.text_log where id = v_lid)
    and (select pending_to is null and seen_to >= now() - interval '90 minutes' from public.report_texts where signup_id = sf and kind = 'sold')) || '; ';
  -- the site's cap: 50 texts a day (Tim told once)
  insert into public.text_log (to_norm, body, purpose, status) select '+64290000000', 'rb', 'rb_test', 'queued' from generate_series(1, greatest(0, 50 - (select count(*) from public.text_log
    where created_at > now() - interval '1 day' and status in ('queued', 'sent'))));
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || se::text;   -- se asked 3 times today above
  update public.report_texts set status = 'checked', checked_at = now() where signup_id = se;
  update public.report_texts set mobile = '029 9999 9706', mobile_e164 = '+642999999706' where signup_id = se;
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9707"}');
  j2 := public.report_public_texts(tke, 'rb-tx-net-f', '{"suburb": "Rbvale", "mobile": "029 9999 9708"}');
  out := out || 'the site''s 50 a day: refused, Tim''s email handed over the first time only: ' || (j->>'reason' = 'busy_texts' and j->>'tell_tim' = 'true' and j2->>'reason' = 'busy_texts'
    and j2->>'tell_tim' = 'false') || '; ';
  -- (fifth review) a call's text refused by the cap: the call kept (no text), and the day's first refusal hands over Tim's email too
  delete from public.offer_hits where kind = 'report_text_cap';   -- as on a new day: no refusal yet
  j := public.report_public_texts(tke, 'rb-tx-net-f', '{"call": "true", "mobile": "029 9999 9721"}');
  j2 := public.report_public_texts(tke, 'rb-tx-net-f', '{"call": "true", "mobile": "029 9999 9722"}');
  out := out || '(fifth review) a call''s text refused by the cap: the call kept with no text, Tim''s email handed over the first time only: ' || coalesce((j->>'ok' = 'true' and j->'send' = 'null'::jsonb
    and j->>'mobile' = '029 9999 9721' and j->>'tell_tim' = 'true' and j ? 'tim_email' and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and j2->>'tell_tim' = 'false'
    and (select mobile_e164 = '+642999999722' and status = 'waiting' and call_words is null from public.report_texts where signup_id = se and kind = 'call')
    and not exists (select 1 from public.text_log where to_norm in ('+642999999721', '+642999999722'))), false) || '; ';
  delete from public.report_texts where signup_id = se and kind = 'call';
  delete from public.text_log where purpose = 'rb_test';
  -- their own stop on the card
  j := public.report_public_texts(tkc, 'rb-tx-net-d', '{"stop": "true"}');
  out := out || 'their stop on the card: stopped now, the card says off: ' || (j->'texts'->>'state' = 'stopped' and (select status = 'stopped' and stop_how = 'page' and stopped_at is not null
    from public.report_texts where signup_id = sc)) || E';\n';

  -- ── 5b. (third review) the replies read last were starved (ours may be buried among other replies, so a STOP may be missed): no new
  -- text of any kind until a read comes back clean; Tim's email handed over once a day ──
  update public.report_texts set last_text_at = now() - interval '1 day', seen_to = now() - interval '2 hours' where signup_id = sa and kind = 'sold';   -- due, with Rbhill's two sales
  j := public.report_texts_replies_state('starved');
  j2 := public.report_texts_replies_state('starved');
  out := out || 'starved: texts held, Tim''s email handed over the first time only: ' || coalesce((j->>'held' = 'true' and j->>'tell_tim' = 'true' and j ? 'tim_email'
    and j2->>'held' = 'true' and j2->>'tell_tim' = 'false' and public.report_texts_held()
    and (select texts_replies_starved_at is not null and texts_starved_told_at is not null from public.offer_settings limit 1)), false) || '; ';
  v_n2 := (select count(*) from public.text_log where status not in ('reply', 'note'));
  j := public.report_texts_run();
  update public.offer_hits set at = at - interval '2 days' where kind = 'report_texts' and net = 'sig:' || sj::text;
  j2 := public.report_public_texts(tkj, 'rb-tx-net-q', '{"suburb": "Rbvale", "mobile": "029 9999 9748"}');
  ok := true;
  begin perform public.text_log_queue('{"to": "+642999999749", "body": "Rb", "purpose": "rb_test"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Texts are paused: replies to texts may be missed'; end;
  out := out || 'while held: the daily run sends nothing (and says held), the card is off (its state and its ask), a call sends no text, the shared sender refuses: ' || coalesce((j->>'held' = 'true'
    and j->'texts' = '[]'::jsonb and j2->>'reason' = 'off' and public.report_public_report(tkj, 'rb-tx-net-q')->'texts'->>'on' = 'false'
    and public.report_public_texts(tkj, 'rb-tx-net-q', '{"call": "true", "mobile": "029 9999 9748"}')->'send' = 'null'::jsonb and ok
    and (select count(*) from public.text_log where status not in ('reply', 'note')) = v_n2), false) || '; ';
  j := public.report_texts_reply('rb-reply-held', '+642999999741', 'Thanks, got it', 'rb-mm-k2');
  out := out || 'and replies are still read: ' || coalesce((j->>'ok' = 'true' and j->>'tell_tim' = 'true'), false) || '; ';
  perform public.report_texts_reply_told((j->>'log_id')::uuid);
  j := public.report_texts_replies_state('unsent');
  j2 := public.report_texts_replies_state('starved');
  update public.offer_settings set texts_starved_told_at = texts_starved_told_at - interval '25 hours';
  out := out || 'Tim''s email did not go: told on the next starved read; and again the next day: ' || coalesce((j->>'held' = 'true' and j2->>'tell_tim' = 'true'
    and public.report_texts_replies_state('starved')->>'tell_tim' = 'true' and public.report_texts_replies_state('starved')->>'tell_tim' = 'false'), false) || '; ';
  j := public.report_texts_replies_state('clean');
  j2 := public.report_texts_run();
  out := out || 'a read that comes back clean lifts the hold: the daily run sends again: ' || coalesce((j->>'held' = 'false' and not public.report_texts_held() and not (j2 ? 'held')
    and exists (select 1 from jsonb_array_elements(j2->'texts') e where e->>'to' = '+642999999701' and e->>'body' like '2 more sales in Rbhill%')), false) || E';\n';
  for v_r in select e from jsonb_array_elements(j2->'texts') e loop
    perform public.text_log_result(((v_r.e)->>'log_id')::uuid, 'rb-mm-5b', null);
  end loop;

  -- ── 5c. (fourth review) no clean read of the replies in the last 2 hours (a read that keeps failing): held as stale, as when starved;
  -- Tim's email handed over once a day (when the replies were last read cleanly); a clean read lifts it ──
  update public.offer_settings set texts_replies_clean_at = now() - interval '3 hours';
  v_n2 := (select count(*) from public.text_log where status not in ('reply', 'note'));
  j := public.report_texts_replies_state('unread');
  j2 := public.report_texts_replies_state('unread');
  out := out || 'no clean read in 2 hours: held as stale; a failed read hands over Tim''s email once a day, with when the replies were last read: ' || coalesce((
    public.report_texts_hold() = 'stale' and public.report_texts_held() and j->>'held' = 'true' and j->>'hold' = 'stale' and j->'stale'->>'tell_tim' = 'true' and j->'stale' ? 'tim_email'
    and j->'stale'->>'since' ~ '^[0-9]{1,2}:[0-9]{2}(am|pm) on [0-9]{1,2} [A-Z][a-z]{2}$'
    and j->'stale'->>'since' = to_char((now() - interval '3 hours') at time zone 'Pacific/Auckland', 'FMHH12:MI') || lower(to_char((now() - interval '3 hours') at time zone 'Pacific/Auckland', 'AM'))
      || ' on ' || to_char((now() - interval '3 hours') at time zone 'Pacific/Auckland', 'FMDD Mon')
    and j2->>'held' = 'true' and j2->'stale'->>'tell_tim' = 'false'), false) || '; ';
  j := public.report_texts_run();
  ok := true;
  begin perform public.text_log_queue('{"to": "+642999999749", "body": "Rb", "purpose": "rb_test"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Texts are paused: replies to texts may be missed'; end;
  perform set_config('request.jwt.claims', agent, true);
  j2 := public.agent_report_signups(la);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'while stale: the daily run sends nothing (held, why, Tim already told today), the card off, the shared sender refuses, the lead says held: ' || coalesce((j->>'held' = 'true'
    and j->>'hold' = 'stale' and j->'texts' = '[]'::jsonb and j->'stale'->>'tell_tim' = 'false' and public.report_public_report(tka, 'rb-tx-net-a')->'texts'->>'on' = 'false' and ok
    and j2->0->'texts'->>'held' = 'true' and (select count(*) from public.text_log where status not in ('reply', 'note')) = v_n2), false) || '; ';
  j := public.report_texts_replies_state('stale_unsent');
  j2 := public.report_texts_replies_state('unread');
  update public.offer_settings set texts_stale_told_at = texts_stale_told_at - interval '25 hours';
  out := out || 'Tim''s email did not go: handed over on the next failed read; and again the next day: ' || coalesce((j->>'held' = 'true' and j2->'stale'->>'tell_tim' = 'true'
    and public.report_texts_replies_state('unread')->'stale'->>'tell_tim' = 'true' and public.report_texts_replies_state('unread')->'stale'->>'tell_tim' = 'false'), false) || '; ';
  perform public.report_texts_replies_state('starved');
  j := public.report_texts_replies_state('unread');
  out := out || 'starved as well: held as starved (its own email), no stale email: ' || coalesce((j->>'hold' = 'starved' and not (j ? 'stale')), false) || '; ';
  update public.offer_settings set texts_on = false;
  update public.offer_settings set texts_replies_starved_at = null;
  out := out || 'switched off: never held as stale: ' || coalesce((public.report_texts_hold() is null and public.report_texts_stale_tell() is null), false) || '; ';
  -- (fifth review) switched off: the shared sender refuses too (not held, yet nothing is queued); a STOP is still honoured (it never sends)
  ok := true;
  begin perform public.text_log_queue('{"to": "+642999999749", "body": "Rb", "purpose": "rb_test"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Texts are switched off'; end;
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at, provider_id) values ('+642999999719', 'Rb text', 'rb_test', 'sent', now() - interval '1 day', now() - interval '1 day', 'rb-mm-719');
  j2 := public.report_texts_reply('rb-reply-off-1', '+642999999719', 'STOP', 'rb-mm-719', null);
  out := out || '(fifth review) switched off: the shared sender refuses ("Texts are switched off"), nothing queued; a stop is still honoured: ' || coalesce((ok
    and not exists (select 1 from public.text_log where to_norm = '+642999999749' and purpose = 'rb_test')
    and j2->>'stop' = 'true' and public.text_stopped('+642999999719')), false) || '; ';
  update public.offer_settings set texts_on = true;
  j := public.report_texts_replies_state('clean');
  ok := public.text_log_queue('{"to": "+642999999749", "body": "Rb", "purpose": "rb_test"}') is not null;
  delete from public.text_log where to_norm = '+642999999749' and purpose = 'rb_test';
  out := out || '(fifth review) switched on and not held: the shared sender queues: ' || ok || '; ';
  perform set_config('request.jwt.claims', agent, true);
  j2 := public.agent_report_signups(la);
  perform set_config('request.jwt.claims', '', true);
  out := out || 'a clean read lifts it: not held, the card on again, the lead no longer says held: ' || coalesce((j->>'held' = 'false' and public.report_texts_hold() is null
    and public.report_public_report(tka, 'rb-tx-net-a')->'texts'->>'on' = 'true'
    and j2->0->'texts'->>'held' = 'false' and (select texts_replies_clean_at = now() from public.offer_settings limit 1)), false) || E';\n';

  -- ── 6. replies ──
  -- (review) only a reply to a text of ours is taken: by its original message id (MessageMedia's message_id) or our reference
  -- (fifth review) a reply to Tim's own text from a number we texted lately: left alone unless it is a stop (below)
  j := public.report_texts_reply('rb-reply-tim', '+642999999701', 'Hello', 'rb-tims-own-message', null);
  j2 := public.report_texts_reply('rb-reply-tim2', '+642999999701', 'Hello', null, null);
  ok := public.report_texts_reply('rb-reply-tim3', '+642999999716', 'STOP', 'rb-tims-own-message', null)->>'ours' = 'false';
  out := out || 'a reply to a text that isn''t ours (Tim''s own web-to-text or LockedOn): left untouched, nothing logged or stopped; a stop to one from a number we never texted too: ' || (j->>'ours' = 'false' and j2->>'ours' = 'false' and ok
    and not exists (select 1 from public.text_log where provider_id in ('rb-reply-tim', 'rb-reply-tim2', 'rb-reply-tim3'))
    and (select status <> 'stopped' from public.report_texts where signup_id = sa and kind = 'sold') and not public.text_stopped('+642999999701') and not public.text_stopped('+642999999716')) || '; ';
  -- (fifth review) a stop whose message id or reference matches none of our texts, from a number we texted in the last 30 days: ours
  -- (the fallback applies whenever the reply matched none of our texts, not only when it carried no ids)
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at) values ('+642999999717', 'Rb text', 'rb_test', 'sent', now() - interval '3 days', now() - interval '3 days')
    returning id into v_lid;
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at) values ('+642999999718', 'Rb text', 'rb_test', 'unknown', null, now() - interval '2 days');
  -- (sixth review) on that path (an id or reference given, none of ours) only the bare word is taken: anything more answers someone else's text
  v_c1 := gen_random_uuid();
  j := public.report_texts_reply('rb-reply-unk-4', '+642999999718', 'Can you stop by at 5?', 'rb-mm-not-held', null);
  j2 := public.report_texts_reply('rb-reply-unk-5', '+642999999718', 'Stop texting me', null, v_c1::text);
  out := out || '(sixth review) more than the bare word with an id or reference we don''t hold, from a number we texted lately ("Can you stop by at 5?", "Stop texting me"): not ours, nothing logged or stopped: ' || coalesce((
    j->>'ours' = 'false' and j2->>'ours' = 'false' and not public.text_stopped('+642999999718')
    and not exists (select 1 from public.text_log where provider_id in ('rb-reply-unk-4', 'rb-reply-unk-5'))), false) || '; ';
  j := public.report_texts_reply('rb-reply-unk-1', '+642999999717', 'STOP', 'rb-mm-not-held', null);
  j2 := public.report_texts_reply('rb-reply-unk-2', '+642999999718', 'Opt out.', null, v_c1::text);
  v_x := public.report_texts_reply('rb-reply-unk-3', '+642999999717', 'Who is this?', 'rb-mm-not-held', null)->>'ours';
  out := out || '(fifth review) a bare stop carrying a message id or reference we don''t hold, from a number we texted lately: ours, the number stopped, logged with the text it answers; not a stop: left alone: ' || coalesce((
    j->>'ok' = 'true' and j->>'stop' = 'true' and not (j ? 'ours') and public.text_stopped('+642999999717')
    and (select reply_to = v_lid from public.text_log where provider_id = 'rb-reply-unk-1' and status = 'reply')
    and j2->>'stop' = 'true' and j2->>'matched' = 'true' and public.text_stopped('+642999999718')
    and v_x = 'false' and not exists (select 1 from public.text_log where provider_id = 'rb-reply-unk-3')), false) || '; ';
  -- (sixth review) matched only by its number: Tim's email handed over too (the words, by_number), marked to be told until the door has told him
  out := out || '(sixth review) a stop matched only by its number hands Tim''s email over (his email, the words, by number), its row waits to be told: ' || coalesce((
    j->>'tell_tim' = 'true' and j->>'by_number' = 'true' and j->>'matched' = 'true' and j->>'words' = 'STOP' and j->>'from' = '+642999999717'
    and j->>'log_id' = (select id::text from public.text_log where provider_id = 'rb-reply-unk-1' and status = 'reply')
    and coalesce(j->>'tim_email', '') = coalesce((select nullif(x.email, '') from public.site_profile x where x.id limit 1), '')
    and j2->>'tell_tim' = 'true' and j2->>'by_number' = 'true'
    and (select error like 'STOP: % stopped; matched by number only; Tim to be told' from public.text_log where provider_id = 'rb-reply-unk-1' and status = 'reply')), false) || '; ';
  j2 := public.report_texts_reply('rb-reply-unk-1', '+642999999717', 'STOP', 'rb-mm-not-held', null);
  perform public.report_texts_reply_told((j->>'log_id')::uuid);
  out := out || '(sixth review) read again before Tim was told (his email failed): handed over again, still by number, and once told, read again: done: ' || coalesce((
    j2->>'tell_tim' = 'true' and j2->>'by_number' = 'true' and j2->>'log_id' = j->>'log_id'
    and public.report_texts_reply('rb-reply-unk-1', '+642999999717', 'STOP', 'rb-mm-not-held', null)->>'again' = 'true'
    and (select error like 'STOP: % stopped; matched by number only; Tim told by email' from public.text_log where provider_id = 'rb-reply-unk-1' and status = 'reply')
    and (select count(*) from public.text_log where provider_id = 'rb-reply-unk-1' and status = 'reply') = 1), false) || '; ';
  -- (sixth review) the 30 days hold on that path too: a bare stop with an id we don't hold, from a number last texted 40 days ago
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at) values ('+642999999720', 'Rb text', 'rb_test', 'sent', now() - interval '40 days', now() - interval '40 days');
  j := public.report_texts_reply('rb-reply-unk-6', '+642999999720', 'STOP', 'rb-mm-not-held', null);
  out := out || '(sixth review) a bare stop with an id we don''t hold, from a number last texted 40 days ago: not ours, nothing logged or stopped: ' || coalesce((
    j->>'ours' = 'false' and not public.text_stopped('+642999999720') and not exists (select 1 from public.text_log where provider_id = 'rb-reply-unk-6')), false) || '; ';
  -- (fourth review) a stop with neither MessageMedia's id of our message nor our reference: ours when its sender is a number we texted in
  -- the last 30 days (a text sent, or unknown); any other reply with neither is left alone
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at) values ('+642999999713', 'Rb text', 'rb_test', 'sent', now() - interval '5 days', now() - interval '5 days')
    returning id into v_lid;
  insert into public.text_log (to_norm, body, purpose, status, created_at) values ('+642999999714', 'Rb text', 'rb_test', 'unknown', now() - interval '40 days');
  insert into public.text_log (to_norm, body, purpose, status, error, created_at) values ('+642999999715', 'Rb text', 'rb_test', 'failed', 'Rb failed', now() - interval '1 day');
  j := public.report_texts_reply('rb-reply-noid-1', '+642999999713', 'Hello, is this Tim?', null, null);
  j2 := public.report_texts_reply('rb-reply-noid-2', '+642999999714', 'STOP', null, null);
  v_x := public.report_texts_reply('rb-reply-noid-3', '+642999999715', 'STOP', null, null)->>'ours';
  ok := public.report_texts_reply('rb-reply-noid-4', '+642999999716', 'STOP', '', '')->>'ours' = 'false';
  out := out || '(fourth review) a reply with neither id that is not a stop, or a stop from a number last texted 40 days ago, whose text failed, or never texted: left alone: ' || coalesce((
    j->>'ours' = 'false' and j2->>'ours' = 'false' and v_x = 'false' and ok and not exists (select 1 from public.text_log where provider_id like 'rb-reply-noid-%')
    and not public.text_stopped('+642999999713') and not public.text_stopped('+642999999714') and not public.text_stopped('+642999999715')), false) || '; ';
  j := public.report_texts_reply('rb-reply-noid-5', '+642999999713', ' Stop. ', null, null);
  out := out || 'a stop with neither id from a number we texted 5 days ago: ours, the number stopped for good, logged with the text it answers, (sixth review) Tim''s email handed over: ' || coalesce((j->>'ok' = 'true'
    and j->>'stop' = 'true' and public.text_stopped('+642999999713') and j->>'tell_tim' = 'true' and j->>'by_number' = 'true'
    and (select reply_to = v_lid from public.text_log where provider_id = 'rb-reply-noid-5' and status = 'reply')), false) || '; ';
  -- (sixth review) with no ids at all the whole stop rule still applies, as before
  insert into public.text_log (to_norm, body, purpose, status, sent_at, created_at) values ('+642999999723', 'Rb text', 'rb_test', 'sent', now() - interval '2 days', now() - interval '2 days');
  j := public.report_texts_reply('rb-reply-noid-6', '+642999999723', 'Can you stop by at 5?', null, null);
  out := out || '(sixth review) with neither id, a stop by the whole rule from a number we texted lately ("Can you stop by at 5?"): ours, stopped, Tim''s email handed over by number: ' || coalesce((
    j->>'stop' = 'true' and j->>'tell_tim' = 'true' and j->>'by_number' = 'true' and public.text_stopped('+642999999723')), false) || '; ';
  j := public.report_texts_reply('rb-reply-1', '+642999999701', '  Stop ', 'rb-mm-1');
  j2 := public.report_texts_reply('rb-reply-1', '+642999999701', '  Stop ', 'rb-mm-1');
  out := out || 'a reply of only stop (any case, spaces trimmed): every request with that number stopped at once, logged once, with the text it answers, (sixth review) matched by its id: no email: ' || (j->>'stop' = 'true' and j2->>'again' = 'true'
    and not (j ? 'tell_tim')
    and (select status = 'stopped' and stop_how = 'reply' from public.report_texts where signup_id = sa and kind = 'sold')
    and (select count(*) from public.text_log where status = 'reply' and provider_id = 'rb-reply-1') = 1
    and (select reply_to = (select id from public.text_log where provider_id = 'rb-mm-1' and status <> 'reply') from public.text_log where provider_id = 'rb-reply-1' and status = 'reply')) || '; ';
  -- (review) the number is stopped for good, from any sign-up
  out := out || 'the number is remembered as stopped, once: ' || (public.text_stopped('+642999999701') and (select count(*) from public.text_log where to_norm = '+642999999701' and purpose = 'stop' and status = 'note') = 1) || '; ';
  perform public.report_public_report(tkb, 'rb-tx-net-b');
  v_n := (select count(*) from public.text_log where to_norm = '+642999999701' and status not in ('reply', 'note'));
  j := public.report_public_texts(tkb, 'rb-tx-net-b', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  j2 := public.report_public_texts(tkb, 'rb-tx-net-b', '{"call": "true", "mobile": "029 9999 9701"}');
  ok := true;
  begin perform public.text_log_queue('{"to": "+642999999701", "body": "Rb", "purpose": "rb_test"}'); ok := false; exception when others then ok := ok and sqlerrm = 'That number has asked us to stop texting it'; end;
  out := out || 'another sign-up with that number: the card refused ("That number has asked us to stop texting it"), a call keeps it for Tim with no text, the shared sender refuses it: ' || (
    j->>'reason' = 'number_stopped' and j2->>'ok' = 'true' and j2->'send' = 'null'::jsonb and ok
    and (select count(*) from public.text_log where to_norm = '+642999999701' and status not in ('reply', 'note')) = v_n
    and public.report_public_report(tka, 'rb-tx-net-a')->'texts'->>'number_stopped' = 'true') || '; ';
  -- a reply that came with no number, or with words for a number: logged with the number we texted (never refused, never read again)
  insert into public.text_log (to_norm, body, purpose, status, sent_at, provider_id) values ('+642999999709', 'Rb text', 'rb_test', 'sent', now(), 'rb-mm-709');
  j := public.report_texts_reply('rb-reply-empty', '', 'Hello there', 'rb-mm-709');
  j2 := public.report_texts_reply('rb-reply-words', 'Rbsender', 'Who is this?', 'rb-mm-709');
  out := out || 'a reply with an empty or non-numeric sender: logged, its number the one we texted, Tim told: ' || (j->>'ok' = 'true' and j->>'tell_tim' = 'true' and j->>'from' = '+642999999709'
    and j2->>'tell_tim' = 'true' and (select count(*) from public.text_log where status = 'reply' and provider_id in ('rb-reply-empty', 'rb-reply-words') and to_norm = '+642999999709') = 2) || '; ';
  ok := true;
  for v_x in select unnest(array['STOP ALL', 'unsubscribe', 'End', 'cancel', 'QUIT', 'stop.', 'Stop!', 'Opt out', 'optout', 'Stop please', 'Please stop texting me', 'can you stop sending these', 'No more texts thanks',
      'pls stop', 'Unsubscribe me', 'End.']) loop
    ok := ok and (public.report_texts_reply('rb-reply-w-' || md5(v_x), '+642999999709', v_x, 'rb-mm-709')->>'stop') = 'true';
  end loop;
  for v_x in select unnest(array['Ending soon?', 'Unstoppable', 'Can Tim call me?', 'Thanks', 'End of Jan suits for an appraisal', 'Cancel my Tuesday, can we do Friday?', 'Quite keen to talk',
      'I would like you to stop by on Friday afternoon to see the house please']) loop
    ok := ok and (public.report_texts_reply('rb-reply-n-' || md5(v_x), '+642999999709', v_x, 'rb-mm-709')->>'stop') = 'false';
  end loop;
  out := out || '(second review) and its kin: exactly stop, stop all, unsubscribe, end, cancel, quit or opt out (end punctuation taken off), the word stop or unsubscribe in 40 characters or fewer, or "stop texting", "stop sending" or "no more texts"; not "End of Jan suits for an appraisal": ' || ok || '; ';
  j := public.report_texts_reply('rb-reply-eoj', '+642999999709', 'End of Jan suits for an appraisal', 'rb-mm-709');
  j2 := public.report_texts_reply('rb-reply-bare', '+642999999709', 'STOP.', 'rb-mm-709');
  out := out || '"End of Jan suits for an appraisal" is not a stop and Tim is emailed it; a bare "Stop." is a stop with no email: ' || (j->>'stop' = 'false' and j->>'tell_tim' = 'true'
    and j->>'words' = 'End of Jan suits for an appraisal' and j2->>'stop' = 'true' and not (j2 ? 'tell_tim')) || '; ';
  j := public.report_texts_reply('rb-reply-pls', '+642999999709', 'pls stop', 'rb-mm-709');
  j2 := public.report_texts_reply('rb-reply-ptx', '+642999999709', 'Please stop texting me thanks', 'rb-mm-709');
  out := out || '"pls stop" and "Please stop texting me thanks": stops, done, and Tim is emailed the words too: ' || (j->>'stop' = 'true' and j->>'matched' = 'true' and j->>'tell_tim' = 'true' and j->>'words' = 'pls stop'
    and j2->>'stop' = 'true' and j2->>'matched' = 'true' and j2->>'tell_tim' = 'true' and j2->>'words' = 'Please stop texting me thanks' and public.text_stopped('+642999999709')) || '; ';
  j := public.report_texts_reply('rb-reply-pls', '+642999999709', 'pls stop', 'rb-mm-709');
  perform public.report_texts_reply_told((j->>'log_id')::uuid);
  out := out || 'a worded stop read again before Tim''s email went: told again; once told, never again: ' || (j->>'tell_tim' = 'true'
    and public.report_texts_reply('rb-reply-pls', '+642999999709', 'pls stop', 'rb-mm-709')->>'again' = 'true'
    and (select error like 'STOP: % stopped; Tim told by email' from public.text_log where provider_id = 'rb-reply-pls' and status = 'reply')) || '; ';
  update public.offer_settings set texts_on = false;
  j := public.report_texts_reply('rb-reply-2', '+642999999704', 'stop', 'rb-mm-3');
  out := out || 'a stop is honoured with the off switch on: ' || (j->>'stop' = 'true' and (select status = 'stopped' from public.report_texts where signup_id = sd)) || '; ';
  update public.offer_settings set texts_on = true;
  j := public.report_texts_reply('rb-reply-3', '+642999999703', 'Please call me after Friday', null, (select id::text from public.text_log where provider_id = 'rb-mm-2' and status <> 'reply'));
  out := out || 'any other reply (matched by our reference): Tim told (his email, the number, the words, who has it), nothing stopped: ' || (j->>'stop' = 'false' and j->>'tell_tim' = 'true'
    and j->>'from' = '+642999999703' and j->>'words' = 'Please call me after Friday' and jsonb_array_length(j->'who') = 2) || '; ';   -- two sign-ups have that number (the twin above)
  j2 := public.report_texts_reply('rb-reply-3', '+642999999703', 'Please call me after Friday', 'rb-mm-2');
  perform public.report_texts_reply_told((j2->>'log_id')::uuid);
  out := out || 'read again before his email went: told again (his email failed); once told, never again: ' || (j2->>'tell_tim' = 'true' and j2->>'log_id' = j->>'log_id'
    and public.report_texts_reply('rb-reply-3', '+642999999703', 'x', 'rb-mm-2')->>'again' = 'true'
    and (select count(*) from public.text_log where status = 'reply' and provider_id = 'rb-reply-3') = 1) || '; ';
  ok := true;
  begin perform public.report_texts_reply('rb reply; drop', '+642999999703', 'x', 'rb-mm-2'); ok := false; exception when others then ok := ok and sqlerrm = 'Not a reply id'; end;
  out := out || 'a reply id that isn''t one refused: ' || ok || '; ';
  j := public.report_public_texts(tka, 'rb-tx-net-a', '{"suburb": "Rbvale", "mobile": "029 9999 9701"}');
  out := out || 'after a stop the card can ask again (a fresh yes); the number already checked is on at once (three asks used today here, so refused): ' || (j->>'reason' = 'too_many_texts') || '; ';
  -- lifted only by a database note on Tim's say-so
  insert into public.text_log (to_norm, body, purpose, status, created_at) values ('+642999999701', 'Lifted on Tim''s say-so (a test)', 'stop_lifted', 'note', now() + interval '1 second');
  out := out || 'a stop is lifted only by a note in the database: ' || (not public.text_stopped('+642999999701')) || E';\n';
  insert into public.text_log (to_norm, body, purpose, status, created_at) values ('+642999999701', 'Stopped again (a test)', 'stop', 'note', now() + interval '2 seconds');

  -- ── 7. Tim's lead page ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_signups(la);
  out := out || 'the lead''s sign-up carries its texts: the suburb, stopped by reply, the texts newest first (at most 5): ' || (
    j->0->'texts'->>'suburb' = 'Rbhill' and j->0->'texts'->>'status' = 'stopped' and j->0->'texts'->>'stop_how' = 'reply' and j->0->'texts'->>'checked_at' is not null
    and jsonb_array_length(j->0->'texts'->'sent') between 1 and 5 and j->0->'texts'->'sent'->0->>'body' like '2 more sales in Rbhill%'
    and j->0->>'relab_state' is null and j->0 ? 'lives'
    and j->0->'texts'->'call'->>'mobile' = '029 9999 9701' and j->0->'texts'->'call'->>'status' = 'stopped') || '; ';
  update public.offer_settings set texts_on = false;
  out := out || '(third review) the texts say whether texting is switched on: ' || coalesce(j->0->'texts'->>'texts_on' = 'true' and public.agent_report_signups(la)->0->'texts'->>'texts_on' = 'false', false) || '; ';
  update public.offer_settings set texts_on = true;
  out := out || '(review) the texts shown with their link''s code masked, and the number marked as having asked to stop: ' || (
    not exists (select 1 from jsonb_array_elements(j->0->'texts'->'sent') e where e->>'body' ~ '\?s=[A-Za-z0-9_-]{12}')
    and exists (select 1 from jsonb_array_elements(j->0->'texts'->'sent') e where e->>'body' like '%/sales-report/?s=… Tim McGuire%')
    and j->0->'texts'->>'number_stopped' = 'true') || '; ';
  -- (review) Tim's "Stop texts to this number": every request with it stopped, noted with who tapped it, for good
  j := public.agent_report_text_stop(sc);
  j2 := public.agent_report_text_stop(sc);
  out := out || 'Tim''s stop of a number: noted once with who tapped it, every request with it stopped (the twin''s as "tim"), then refused from any sign-up: ' || (j->>'ok' = 'true' and j->>'stopped' = '1'
    and j2->>'again' = 'true' and public.text_stopped('+642999999703')
    and (select count(*) from public.text_log where to_norm = '+642999999703' and purpose = 'stop' and status = 'note' and body like 'Tim stopped texts to this number on the lead (%@%)') = 1
    and (select status = 'stopped' and stop_how = 'tim' from public.report_texts where id = v_l1)
    and (select status = 'stopped' and stop_how = 'page' from public.report_texts where signup_id = sc)
    and public.agent_report_signups(lc)->0->'texts'->>'number_stopped' = 'true') || '; ';
  j := public.agent_report_text_stop(sh);
  out := out || '(second review) Tim''s stop on a sign-up whose call and sold numbers differ: both numbers stopped: ' || (j->>'ok' = 'true'
    and public.text_stopped('+642999999751') and public.text_stopped('+642999999752')
    and (select count(*) from public.report_texts where signup_id = sh and status = 'stopped') = 2) || '; ';
  ok := true;
  begin perform set_config('request.jwt.claims', '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    perform public.agent_report_text_stop(sd); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || 'only Tim may stop a number: ' || ok || '; ';
  perform set_config('request.jwt.claims', agent, true);
  ok := true;
  begin perform set_config('request.jwt.claims', '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    perform public.agent_report_signups(la); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || 'nobody else reads them: ' || ok || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
