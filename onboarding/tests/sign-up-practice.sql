-- Rollback test for migration 119 (the sign-up page). tests/sign-up-rollback.js puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid2 uuid; k text;  sid uuid; sid2 uuid; ag uuid; ag2 uuid; p1 uuid; p2 uuid; px uuid; oid1 uuid; snap jsonb; ts bigint; u uuid[];
  ag3 uuid; p3 uuid; p4 uuid; two jsonb; fa jsonb; fb jsonb; at0 timestamptz; agent text; owner1 text; owner2 text; seen text; stale text; stranger text; b_agr text; b_sig text; b_ev text; b_snaps text; b_funcs text; b_trg text; b_pol text; b_views text; b_pri text;
  fee jsonb := '{"flat":"10,000","thr":"400000","aboveType":"pct","pct":"2","thr2":"600000","pct2":"1.5","min":"9000"}'; shown jsonb := '{"button":"I agree and sign","front_page":{"rb":"words"},"signing_method":"forged","config":{"flat":"1"},"tap":{"x":1},"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"},{"guide":"sale_purchase","version":"RB1","file":"b.pdf"}]}';
begin
  ts := extract(epoch from now())::bigint;
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  stale := replace(owner1, (ts + 1)::text, (ts - 60)::text); stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid; insert into public.properties (address) values ('10 Rbhome Street, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'priorities', public.ap_pri_set(null), 'fee', fee || '{"flat":"77,777"}'),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-1', pid, '9 Rbhome Street, Rbvale', '{"agent_notes":"RB private"}', 'draft') returning id into ag;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-2', pid2, '10 Rbhome Street, Rbvale', fee, 'draft') returning id into ag2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p1;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag2, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into px;
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'ap_pri_set');
  select md5(pg_get_functiondef(oid)) || coalesce(proacl::text, '') into b_pri from pg_proc where oid = 'public.ap_pri_set(jsonb)'::regprocedure;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';

set local lock_timeout = '5s';

create table public.signup_settings (
  id boolean primary key default true check (id), usual jsonb not null default '{}'::jsonb check (jsonb_typeof(usual) = 'object' and length(usual::text) <= 2000),
  kicker jsonb not null default '{}'::jsonb check (jsonb_typeof(kicker) = 'object' and length(kicker::text) <= 2000), updated_by text, updated_at timestamptz not null default now());
insert into public.signup_settings default values;
create table public.agreement_summaries (
  agreement_version text not null check (length(agreement_version) between 1 and 60), part int not null check (part between 0 and 40),
  gist text not null check (length(btrim(gist)) between 1 and 400), more text not null default '' check (length(more) <= 4000),
  checked_at timestamptz, checked_by text, updated_at timestamptz not null default now(), primary key (agreement_version, part));
create table public.signup_opens (
  id uuid primary key default gen_random_uuid(), chain_id uuid not null references public.appraisal_views(id), snapshot_id uuid not null references public.appraisal_snapshots(id),
  property_id uuid not null references public.properties(id), agreement_id uuid not null references public.agreements(id) on delete cascade,
  person_id uuid not null references public.agreement_people(id) on delete cascade, email text not null check (email = lower(btrim(email)) and length(email) between 3 and 254),
  mode text not null check (mode in ('distance', 'in_person')), fee jsonb not null check (jsonb_typeof(fee) = 'object'), offers jsonb check (jsonb_typeof(offers) = 'array'),   -- one fee, or the fees to choose from
  opened_by text not null, opened_at timestamptz not null default now(), ends_at timestamptz not null, ended_at timestamptz, ended_why text,
  first_read_at timestamptz, agreed_at timestamptz, codes int not null default 0, code_at timestamptz, check (ends_at > opened_at and ends_at <= opened_at + interval '1 hour'));
create unique index signup_opens_one on public.signup_opens (chain_id, email) where ended_at is null;
create index signup_opens_agreement on public.signup_opens (agreement_id);
create table public.signup_offers (
  agreement_id uuid primary key references public.agreements(id) on delete cascade, offers jsonb not null check (jsonb_typeof(offers) = 'array' and jsonb_array_length(offers) between 2 and 4 and length(offers::text) <= 2000),
  picks jsonb not null default '{}'::jsonb check (jsonb_typeof(picks) = 'object'),   -- each owner's own: { person id: { fee, at, how: 'own' | 'together' } }
  set_by text not null, set_at timestamptz not null default now());
alter table public.signup_settings enable row level security;
alter table public.agreement_summaries enable row level security;
alter table public.signup_opens enable row level security;
alter table public.signup_offers enable row level security;
create policy signup_settings_agent_read on public.signup_settings for select to authenticated using (public.is_agent());
create policy agreement_summaries_agent_read on public.agreement_summaries for select to authenticated using (public.is_agent());
create policy signup_opens_agent_read on public.signup_opens for select to authenticated using (public.is_agent());
create policy signup_offers_agent_read on public.signup_offers for select to authenticated using (public.is_agent());
revoke all on public.signup_settings, public.agreement_summaries, public.signup_opens, public.signup_offers from anon, authenticated;
grant select on public.signup_settings, public.agreement_summaries, public.signup_opens, public.signup_offers to authenticated;

alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed',
  'fee_asked', 'fee_offered'));

create function public.fee_num(v jsonb) returns numeric language sql immutable set search_path = public as $$
  select coalesce(substring(regexp_replace(coalesce(v #>> '{}', ''), '[^0-9.]', '', 'g') from '^([0-9]+\.?[0-9]*|\.[0-9]+)')::numeric, 0) $$;
create function public.fee_missing(f jsonb) returns text language sql immutable set search_path = public as $$
  select case
    when jsonb_typeof(f) is distinct from 'object' then 'the fee'
    when f->>'aboveType' = 'whole' then case when public.fee_num(f->'pct') = 0 then 'the percentage' end          -- a rate on the whole price
    when f->>'aboveType' = 'split' then case when public.fee_num(f->'pct') = 0 then 'the first percentage'        -- the kicker: one rate up to a price, another above it
      when public.fee_num(f->'thr') = 0 then 'the price it goes up to' when public.fee_num(f->'pct2') = 0 then 'the second percentage' end
    when public.fee_num(f->'flat') = 0 then 'the fee'
    when f->>'aboveType' = 'none' then null
    when public.fee_num(f->'thr') = 0 then 'the price it covers'
    when f->>'aboveType' = 'amount' then case when public.fee_num(f->'aboveAmt') = 0 then 'the amount above that price' end
    when public.fee_num(f->'pct') = 0 then 'the rate above that price'
    when public.fee_num(f->'thr2') > 0 and public.fee_num(f->'pct2') = 0 then 'the second rate'
    when public.fee_num(f->'pct2') > 0 and public.fee_num(f->'thr2') = 0 then 'the price the second rate starts at'
    when public.fee_num(f->'thr2') > 0 and public.fee_num(f->'thr2') <= public.fee_num(f->'thr') then 'a second price above the first' end $$;
create function public.fee_pick(f jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, btrim(f->>k)), '{}'::jsonb) from unnest(array['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min']) k
   where jsonb_typeof(f) = 'object' and btrim(coalesce(f->>k, '')) <> '' $$;

create function public.fee_put(f jsonb, p_fee jsonb) returns jsonb language sql immutable set search_path = public as $$
  select (f - array['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min']) || public.fee_pick(p_fee) $$;

create function public.agent_signup_settings_save(p_usual jsonb, p_kicker jsonb) returns timestamptz language plpgsql security definer set search_path = public as $$
declare k text; at timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_usual) is distinct from 'object' or jsonb_typeof(p_kicker) is distinct from 'object' then raise exception 'Those figures couldn''t be read'; end if;
  if coalesce(p_usual->>'aboveType', 'pct') not in ('pct', 'amount', 'none', 'whole', 'split') then raise exception 'Those figures couldn''t be read'; end if;
  for k in select jsonb_object_keys(p_usual) loop if k not in ('flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min') or length(p_usual->>k) > 20 then raise exception 'Those figures couldn''t be read'; end if; end loop;
  for k in select jsonb_object_keys(p_kicker) loop if k not in ('low', 'high', 'from') or length(p_kicker->>k) > 20 then raise exception 'Those figures couldn''t be read'; end if; end loop;
  update public.signup_settings set usual = public.fee_pick(p_usual), kicker = p_kicker, updated_by = auth.jwt()->>'email', updated_at = now() where id returning updated_at into at;
  return at;
end $$;

create function public.agent_agreement_summary(p_version text, p_part int, p_gist text, p_more text, p_checked boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.agreement_summaries;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  insert into public.agreement_summaries as x (agreement_version, part, gist, more, checked_at, checked_by)
    values (p_version, p_part, btrim(p_gist), btrim(coalesce(p_more, '')), case when p_checked then now() end, case when p_checked then auth.jwt()->>'email' end)
  on conflict (agreement_version, part) do update set gist = excluded.gist, more = excluded.more, checked_at = excluded.checked_at, checked_by = excluded.checked_by, updated_at = now()
  returning * into r;
  return to_jsonb(r);
end $$;

create function public.vendor_fee_ask(p_snapshot uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); here jsonb; det jsonb; yes boolean; ev bigint; last public.appraisal_events;
begin
  if auth.uid() is null or em = '' or p_snapshot is null then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot; if s.id is null then raise exception 'Not found'; end if;
  perform public.share_hold(s.chain_id);
  if s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(p->'everyone') is distinct from 'boolean' or jsonb_typeof(p->'choice') is distinct from 'boolean' or jsonb_typeof(p->'ready') is distinct from 'boolean' then
    raise exception 'Please answer each question first'; end if;
  if jsonb_typeof(coalesce(p->'here', '[]'::jsonb)) <> 'array' or length(coalesce(p->>'other', '')) > 200
    or coalesce(p->>'when', '') not in ('Within 3 months', '3 to 6 months', 'Over 6 months', 'Not sure yet') then raise exception 'Please answer each question first'; end if;
  select coalesce(jsonb_agg(lower(r->>'email') order by i), '[]'::jsonb) into here from jsonb_array_elements(s.recipients) with ordinality as x(r, i) where coalesce(p->'here', '[]'::jsonb) @> to_jsonb(i - 1);
  yes := (p->'everyone') = 'true'::jsonb and (p->'choice') = 'true'::jsonb and (p->'ready') = 'true'::jsonb;
  det := jsonb_build_object('version', s.version, 'when', p->>'when', 'here', here, 'everyone', p->'everyone', 'choice', p->'choice', 'ready', p->'ready', 'sample', (p->'sample') is not distinct from 'true'::jsonb, 'yes', yes)
    || case when btrim(coalesce(p->>'other', '')) <> '' then jsonb_build_object('other', btrim(p->>'other')) else '{}'::jsonb end;
  select * into last from public.appraisal_events where chain_id = s.chain_id and actor = em and kind = 'fee_asked' order by id desc limit 1;
  if last.id is not null and last.snapshot_id = s.id and last.detail = det and last.at > now() - interval '1 day' then return jsonb_build_object('yes', yes, 'event_id', case when last.notified_at is null then last.id end); end if;   -- the same again, its answer lost
  if (select count(*) from public.appraisal_events where chain_id = s.chain_id and actor = em and kind = 'fee_asked' and at > now() - interval '1 day') >= 10 then raise exception 'You''ve asked a few times today. Please call Tim'; end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'fee_asked', em, det) returning id into ev;
  return jsonb_build_object('yes', yes, 'event_id', ev);
end $$;

create function public.agent_fee_offer(p_snapshot uuid, p_email text) returns bigint language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ev bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null or not public.appraisal_owner_ok(s.id, p_email) or public.appraisal_withdrawn(s.id) then raise exception 'That appraisal isn''t with that person any more'; end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, seen_at, seen_by)
    values (s.id, s.chain_id, s.property_id, 'fee_offered', lower(auth.jwt()->>'email'), jsonb_build_object('version', s.version, 'to', lower(btrim(p_email))), now(), auth.jwt()->>'email') returning id into ev;
  return ev;
end $$;

create function public.signup_chosen(p_agreement uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when bool_and(f.picks->(p.id::text)->'fee' is not null) and count(distinct f.picks->(p.id::text)->'fee') = 1 then (array_agg(f.picks->(p.id::text)->'fee'))[1] end
    from public.signup_offers f join public.agreement_people p on p.agreement_id = f.agreement_id and p.legal_name <> '' where f.agreement_id = p_agreement $$;
create function public.fee_offered(p_offers jsonb, f jsonb) returns boolean language sql immutable set search_path = public as $$ select exists (select 1 from jsonb_array_elements(p_offers) v where v = f) $$;
create function public.signup_choices(ag public.agreements) returns jsonb language sql stable security definer set search_path = public as $$
  select f.offers from public.signup_offers f where f.agreement_id = ag.id and ag.status = 'draft' and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null)
    and (public.fee_missing(ag.config) is not null or public.fee_offered(f.offers, public.fee_pick(ag.config))) $$;
create function public.signup_unsettled(ag public.agreements) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.signup_offers f where f.agreement_id = ag.id and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null)
    and (public.fee_missing(ag.config) is not null or (ag.status = 'draft' and public.fee_offered(f.offers, public.fee_pick(ag.config)) and public.fee_pick(ag.config) is distinct from public.signup_chosen(ag.id)))) $$;
create function public.signup_offers_hold() returns trigger language plpgsql security definer set search_path = public as $$
declare was public.agreements := new;
begin
  was.status := old.status;   -- as it stands before it goes out
  if old.status = 'draft' and new.status in ('sent', 'parked', 'signed') and public.signup_unsettled(was) then raise exception 'The owners haven''t all chosen the same fee yet'; end if;
  return new;
end $$;
create trigger agreements_offers before update of status on public.agreements for each row execute function public.signup_offers_hold();
create function public.fee_begun(f jsonb) returns boolean language sql immutable set search_path = public as $$
  select public.fee_missing(f) is not null and public.fee_pick(f) - array['aboveType'] - case when public.fee_num(f->'thr') = 250000 then 'thr' else '' end <> '{}' $$;
create function public.signup_settle(p_agreement uuid, p_over boolean) returns void language plpgsql security definer set search_path = public as $$
declare f jsonb := public.signup_chosen(p_agreement);
begin
  update public.agreements a set config = public.fee_put(a.config, f) where a.id = p_agreement and public.signup_choices(a) is not null and (f is not null or public.fee_missing(a.config) is null) and (p_over or not public.fee_begun(a.config)) and a.config is distinct from public.fee_put(a.config, f);
end $$;
create function public.signup_people_moved() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op <> 'INSERT' and old.signed_at is null and (tg_op = 'DELETE' or lower(btrim(old.email)) is distinct from lower(btrim(new.email)) or lower(btrim(old.legal_name)) is distinct from lower(btrim(new.legal_name)) or old.agreement_id <> new.agreement_id) then
    update public.signup_offers f set picks = f.picks - old.id::text where f.agreement_id = old.agreement_id and f.picks ? old.id::text;
  end if;
  if tg_op <> 'INSERT' and exists (select 1 from public.signup_offers where agreement_id = old.agreement_id) then perform public.signup_settle(old.agreement_id, false); end if;
  if tg_op <> 'DELETE' and exists (select 1 from public.signup_offers where agreement_id = new.agreement_id) then perform public.signup_settle(new.agreement_id, false); end if;
  return null;
end $$;
create trigger agreement_people_offers after insert or delete or update of legal_name, email, agreement_id on public.agreement_people for each row execute function public.signup_people_moved();
create function public.agent_fee_set(p_agreement uuid, p_seen timestamptz, p_fee jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare ag public.agreements; L jsonb; x jsonb; k text; miss text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into ag from public.agreements where id = p_agreement for no key update;
  if ag.id is null or ag.status not in ('draft', 'sent', 'parked') then raise exception 'This agreement can no longer be changed'; end if;
  if exists (select 1 from public.agreement_people where agreement_id = ag.id and signed_at is not null) then raise exception 'Someone has agreed, so the fee is fixed'; end if;
  if ag.updated_at is distinct from p_seen then raise exception 'The agreement was changed somewhere else while this was open. Open this page again to see it'; end if;
  if jsonb_typeof(p_fee) is distinct from 'object' or (p_fee ? 'offers' and jsonb_typeof(p_fee->'offers') <> 'array') then raise exception 'That fee couldn''t be read'; end if;
  L := case when p_fee ? 'offers' then p_fee->'offers' else jsonb_build_array(p_fee) end;
  if jsonb_array_length(L) not between 1 and 4 then raise exception 'That fee couldn''t be read'; end if;
  for x in select * from jsonb_array_elements(L) loop
    if jsonb_typeof(x) <> 'object' or coalesce(x->>'aboveType', 'pct') not in ('pct', 'amount', 'none', 'whole', 'split') then raise exception 'That fee couldn''t be read'; end if;
    for k in select jsonb_object_keys(x) loop if k not in ('flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min') or length(x->>k) > 20 then raise exception 'That fee couldn''t be read'; end if; end loop;
    miss := public.fee_missing(x); if miss is not null then raise exception 'Fill in % first', miss; end if;
  end loop;
  select jsonb_agg(public.fee_pick(v) order by i) into L from jsonb_array_elements(L) with ordinality as q(v, i);
  if jsonb_array_length(L) = 1 then
    delete from public.signup_offers where agreement_id = ag.id;
    update public.agreements set config = public.fee_put(config, L->0) where id = ag.id;
  else
    if ag.status <> 'draft' then raise exception 'This agreement has gone out to be signed, so it needs one fee'; end if;
    if (select count(distinct v) <> count(*) or count(distinct coalesce(v->>'min', '')) <> 1 from jsonb_array_elements(L) v) then raise exception 'That fee couldn''t be read'; end if;   -- each a different fee, with the one minimum
    insert into public.signup_offers as f (agreement_id, offers, set_by) values (ag.id, L, auth.jwt()->>'email')
      on conflict (agreement_id) do update set offers = excluded.offers, picks = '{}', set_by = excluded.set_by, set_at = now();
    update public.agreements set config = public.fee_put(config, '{}') where id = ag.id;
  end if;
  update public.signup_opens set ended_at = now(), ended_why = 'the fee was changed' where agreement_id = ag.id and ended_at is null;
  select * into ag from public.agreements where id = ag.id; return to_jsonb(ag);
end $$;
create function public.agent_fee_together(p_agreement uuid, p_seen timestamptz, p_fee jsonb, p_sure boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare ag public.agreements; f jsonb := public.fee_pick(p_fee); who text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into ag from public.agreements where id = p_agreement for no key update;
  if ag.id is null or ag.status <> 'draft' or exists (select 1 from public.agreement_people where agreement_id = ag.id and signed_at is not null) then raise exception 'The fee on this agreement is fixed'; end if;
  if ag.updated_at is distinct from p_seen then raise exception 'The agreement was changed somewhere else while this was open. Open this page again to see it'; end if;
  if not public.fee_offered(coalesce(public.signup_choices(ag), '[]'::jsonb), f) then raise exception 'That fee isn''t one of those offered'; end if;
  select string_agg(coalesce(nullif(btrim(p.pref_name), ''), split_part(btrim(p.legal_name), ' ', 1)), ' and ' order by p.position) into who from public.signup_offers o join public.agreement_people p on p.agreement_id = o.agreement_id and p.legal_name <> ''
   where o.agreement_id = ag.id and o.picks->(p.id::text)->>'how' = 'own' and o.picks->(p.id::text)->'fee' <> f;
  if who is not null and p_sure is not true then raise exception '% chose a different one on their own page. Tap again if that has changed', who; end if;
  update public.signup_offers o set picks = (select coalesce(jsonb_object_agg(p.id, case when o.picks->(p.id::text)->'fee' = f then o.picks->(p.id::text) else jsonb_build_object('fee', f, 'at', now(), 'how', 'together') end), '{}'::jsonb)
    from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '') where o.agreement_id = ag.id;
  perform public.signup_settle(ag.id, true); perform public.log_event(ag.id, auth.jwt()->>'email', 'fee_chosen', jsonb_build_object('fee', f, 'how', 'together'));
  select * into ag from public.agreements where id = ag.id; return to_jsonb(ag);
end $$;
create function public.agent_signup_open(p_snapshot uuid, p_agreement uuid, p_person uuid, p_mode text, p_fee jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ag public.agreements; pr public.agreement_people; em text; miss text; r public.signup_opens; offs jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_mode, '') not in ('distance', 'in_person') then raise exception 'Choose in person or at a distance'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot; if s.id is null then raise exception 'That appraisal hasn''t been sent'; end if;
  perform public.share_hold(s.chain_id);
  select * into ag from public.agreements where id = p_agreement for no key update;
  if ag.id is null or ag.property_id is distinct from s.property_id or not public.timeline_in_cycle(s.property_id, ag.created_at) then raise exception 'That agreement isn''t for this home'; end if;
  if ag.status not in ('draft', 'sent', 'parked') then raise exception 'This agreement can no longer be signed'; end if;
  select * into pr from public.agreement_people where id = p_person and agreement_id = ag.id;
  em := lower(btrim(coalesce(pr.email, '')));
  if pr.id is null or btrim(pr.legal_name) = '' or em = '' then raise exception 'Add this person''s name and email to the agreement first'; end if;
  if pr.signed_at is not null then raise exception '% has already signed', pr.legal_name; end if;
  if (select count(*) from public.agreement_people x where x.agreement_id = ag.id and lower(btrim(x.email)) = em) > 1 then raise exception 'Two people on this agreement share that email. Each owner agrees from their own'; end if;
  if not public.appraisal_owner_ok(s.id, em) or public.appraisal_withdrawn(s.id) then raise exception 'That appraisal isn''t with that person any more'; end if;
  if exists (select 1 from public.appraisal_snapshots n where n.chain_id = s.chain_id and n.version > s.version and public.appraisal_owner_ok(n.id, em) and not public.appraisal_withdrawn(n.id)) then raise exception 'There''s a newer version of this appraisal. Open that one'; end if;
  offs := public.signup_choices(ag);
  miss := public.fee_missing(ag.config); if miss is not null and offs is null then raise exception 'Fill in % first', miss; end if;
  if offs is distinct from (p_fee->'offers') or (offs is null and public.fee_pick(ag.config) is distinct from public.fee_pick(p_fee)) then raise exception 'The fee on this agreement has changed. Check it, then open the page again'; end if;
  update public.signup_opens set ended_at = now(), ended_why = 'opened again' where chain_id = s.chain_id and email = em and ended_at is null;
  insert into public.signup_opens (chain_id, snapshot_id, property_id, agreement_id, person_id, email, mode, fee, offers, opened_by, opened_at, ends_at)
    values (s.chain_id, s.id, s.property_id, ag.id, pr.id, em, p_mode, case when offs is null then public.fee_pick(ag.config) else '{}'::jsonb end, offs, auth.jwt()->>'email', now(), now() + interval '1 hour') returning * into r;
  return to_jsonb(r);
end $$;
create function public.agent_signup_close(p_id uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.signup_opens set ended_at = now(), ended_why = 'locked by Tim' where id = p_id and ended_at is null;
end $$;

create function public.signup_code_claim(p_open uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.signup_opens; nm text; adr text;
begin
  select * into o from public.signup_opens where id = p_open for update;
  if o.id is null or auth.uid() is null or not (public.is_agent() or o.email = lower(coalesce(auth.jwt()->>'email', ''))) then raise exception 'Not found'; end if;
  if o.ended_at is not null or o.ends_at <= now() then raise exception 'This page is locked'; end if;
  if o.codes >= 6 then raise exception 'That''s a lot of codes. Ask Tim to open the page again'; end if;
  if o.code_at > now() - interval '20 seconds' then raise exception 'Please wait a few seconds, then try again'; end if;
  update public.signup_opens set codes = codes + 1, code_at = now() where id = o.id;
  select coalesce(nullif(btrim(pr.pref_name), ''), split_part(btrim(pr.legal_name), ' ', 1)), ag.address into nm, adr from public.agreement_people pr join public.agreements ag on ag.id = pr.agreement_id where pr.id = o.person_id;
  return jsonb_build_object('email', o.email, 'name', nm, 'address', adr);
end $$;

create function public.signin_code_at() returns timestamptz language sql stable security definer set search_path = public as $$
  select max(to_timestamp((x->>'timestamp')::numeric)) from jsonb_array_elements(case when jsonb_typeof(auth.jwt()->'amr') = 'array' then auth.jwt()->'amr' else '[]'::jsonb end) x
   where jsonb_typeof(x) = 'object' and x->>'method' in ('otp', 'magiclink') and jsonb_typeof(x->'timestamp') = 'number' $$;
create function public.signup_live(p_snapshot uuid, p_code boolean) returns public.signup_opens language sql stable security definer set search_path = public as $$
  select o from public.signup_opens o join public.agreements ag on ag.id = o.agreement_id join public.agreement_people pr on pr.id = o.person_id and pr.agreement_id = ag.id
   where auth.uid() is not null and o.snapshot_id = p_snapshot and o.email = lower(coalesce(auth.jwt()->>'email', '')) and lower(btrim(pr.email)) = o.email
     and o.ended_at is null and o.ends_at > now() and o.snapshot_id = public.appraisal_vendor_newest(o.chain_id)
     and ag.status in ('draft', 'sent', 'parked') and ag.property_id = o.property_id
     and case when o.offers is null then public.fee_missing(ag.config) is null and public.fee_pick(ag.config) = o.fee else coalesce(o.offers = public.signup_choices(ag), public.fee_offered(o.offers, public.fee_pick(ag.config))) end     -- the fee, or fees, he confirmed, and nothing else
     and (not p_code or public.signin_code_at() >= date_trunc('second', o.opened_at))
   limit 1 $$;

create function public.signup_agreed(p_snapshot uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('agreement_id', ag.id, 'remaining', (select count(*) from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is null and p.legal_name <> ''), 'cooling_off_until', ag.cooling_off_until, 'already', true)
    from public.signup_opens o join public.agreements ag on ag.id = o.agreement_id join public.agreement_people pr on pr.id = o.person_id and pr.agreement_id = ag.id
   where auth.uid() is not null and o.snapshot_id = p_snapshot and o.email = lower(coalesce(auth.jwt()->>'email', '')) and lower(btrim(pr.email)) = o.email and o.agreed_at is not null and pr.signed_at is not null
     and ag.status in ('draft', 'sent', 'parked', 'signed', 'countersigned')
   order by o.agreed_at desc limit 1 $$;

create function public.vendor_signup_state(p_snapshot uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('open', o.id is not null, 'id', o.id, 'code', o.id is not null and (public.signup_live(p_snapshot, true)).id is null, 'ends_at', o.ends_at, 'agreed', case when o.id is null or o.agreement_id::text = public.signup_agreed(p_snapshot)->>'agreement_id' then public.signup_agreed(p_snapshot) end,
    'names', case when coalesce(public.appraisal_vendor_ok(p_snapshot), false) then (select jsonb_agg(btrim(coalesce(r->>'name', '')) order by i) from public.appraisal_snapshots s, jsonb_array_elements(s.recipients) with ordinality as x(r, i) where s.id = p_snapshot) end)
      || coalesce((select jsonb_build_object('mark', md5(a.config::text || f.picks::text || (select jsonb_agg(jsonb_build_array(p.id, p.legal_name) order by p.id) from public.agreement_people p where p.agreement_id = a.id)::text)) from public.signup_offers f join public.agreements a on a.id = f.agreement_id where f.agreement_id = (public.signup_live(p_snapshot, true)).agreement_id and o.offers is not null), '{}'::jsonb)
    from (select (public.signup_live(p_snapshot, false)).*) o $$;
create function public.signup_seen(ag public.agreements) returns text language sql stable security definer set search_path = public as $$
  select md5(jsonb_build_object('address', ag.address, 'version', ag.agreement_version, 'config', ag.config - 'agent_notes', 'answers', ag.answers - array['guide', 'acks'],
    'people', (select jsonb_agg(jsonb_build_array(p.id, p.legal_name, lower(p.email)) order by p.position, p.id) from public.agreement_people p where p.agreement_id = ag.id),
    'summaries', (select jsonb_agg(jsonb_build_array(x.part, x.gist, x.more) order by x.part) from public.agreement_summaries x where x.agreement_version = ag.agreement_version and x.checked_at is not null))::text) $$;
create function public.vendor_signup_read(p_snapshot uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.signup_opens := public.signup_live(p_snapshot, true); ag public.agreements;
begin
  if o.id is null then raise exception 'This page is locked'; end if;
  update public.signup_opens set first_read_at = now() where id = o.id and first_read_at is null;
  select * into ag from public.agreements where id = o.agreement_id;
  return jsonb_build_object('ends_at', o.ends_at, 'mode', o.mode, 'fee', case when o.offers is null then o.fee when not public.signup_unsettled(ag) then public.fee_pick(ag.config) end, 'seen', public.signup_seen(ag), 'person_id', o.person_id, 'agreed', exists (select 1 from public.agreement_people where id = o.person_id and signed_at is not null),
    'agreement', jsonb_build_object('id', ag.id, 'ref', ag.ref, 'address', ag.address, 'agreement_version', ag.agreement_version, 'config', case when public.signup_unsettled(ag) then public.fee_put(ag.config, '{}') else ag.config end - 'agent_notes', 'answers', ag.answers, 'legal', ag.legal),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'legal_name', p.legal_name, 'pref_name', p.pref_name, 'agreed', p.signed_at is not null) order by p.position), '[]'::jsonb) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> ''),
    'summaries', (select coalesce(jsonb_agg(jsonb_build_object('part', x.part, 'gist', x.gist, 'more', x.more) order by x.part), '[]'::jsonb) from public.agreement_summaries x where x.agreement_version = ag.agreement_version and x.checked_at is not null))
    || case when o.offers is null or public.signup_choices(ag) is null then '{}'::jsonb else (select jsonb_build_object('offers', o.offers, 'mine', f.picks->(o.person_id::text)->'fee',
         'others', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'chosen', f.picks ? p.id::text, 'same', coalesce(f.picks->(p.id::text)->'fee' = f.picks->(o.person_id::text)->'fee', false)) order by p.position), '[]'::jsonb) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '' and p.id <> o.person_id))
         from public.signup_offers f where f.agreement_id = ag.id) end;
end $$;
create function public.vendor_fee_choose(p_snapshot uuid, p_fee jsonb) returns void language plpgsql security definer set search_path = public as $$
declare o public.signup_opens := public.signup_live(p_snapshot, true); f jsonb := public.fee_pick(p_fee);
begin
  if o.id is null then raise exception 'This page is locked'; end if;
  perform 1 from public.agreements where id = o.agreement_id for no key update;   -- one owner's choice waits for another's, or for a tap
  o := public.signup_live(p_snapshot, true); if o.id is null then raise exception 'This page is locked'; end if;
  if exists (select 1 from public.agreement_people where agreement_id = o.agreement_id and signed_at is not null) or exists (select 1 from public.agreements where id = o.agreement_id and status <> 'draft') then raise exception 'The fee is fixed now. Please look at the page again'; end if;
  if o.offers is null or not exists (select 1 from jsonb_array_elements(o.offers) v where v = f) then raise exception 'That fee isn''t one of those offered'; end if;
  if (select picks->(o.person_id::text)->'fee' = f from public.signup_offers where agreement_id = o.agreement_id) then perform public.signup_settle(o.agreement_id, false); return; end if;   -- the same again, its answer lost
  update public.signup_offers set picks = picks || jsonb_build_object(o.person_id, jsonb_build_object('fee', f, 'at', now(), 'how', 'own')) where agreement_id = o.agreement_id;
  perform public.signup_settle(o.agreement_id, false); perform public.log_event(o.agreement_id, o.email, 'fee_chosen', jsonb_build_object('fee', f, 'how', 'own'));
end $$;
create function public.vendor_signup_tick(p_snapshot uuid, p_what text, p_value jsonb) returns void language plpgsql security definer set search_path = public as $$
declare o public.signup_opens := public.signup_live(p_snapshot, true); top int;
begin
  if o.id is null then if public.signup_agreed(p_snapshot) is not null then return; end if; raise exception 'This page is locked'; end if;
  perform 1 from public.agreements where id = o.agreement_id for no key update;   -- a tick waiting on somebody's tap finds it made
  if exists (select 1 from public.agreement_people where agreement_id = o.agreement_id and signed_at is not null) then return; end if;   -- once anyone has agreed, the terms and ticks are fixed
  if p_what = 'legal' then
    if coalesce(p_value #>> '{}', '') not in ('have', 'waive') then raise exception 'Invalid choice'; end if;
    update public.agreements set legal = legal || jsonb_build_object('choice', p_value #>> '{}', 'decided_at', now()) where id = o.agreement_id and status in ('draft', 'sent', 'parked');
    perform public.log_event(o.agreement_id, o.email, 'legal_advice', jsonb_build_object('choice', p_value #>> '{}'));
  elsif p_what in ('guide', 'acks') then
    top := case p_what when 'guide' then 7 else 10 end;
    if jsonb_typeof(p_value) is distinct from 'array' or exists (select 1 from jsonb_array_elements(p_value) x where jsonb_typeof(x) <> 'string' or x #>> '{}' !~ '^[0-9]{1,2}$' or (x #>> '{}')::int > top) then raise exception 'That tick couldn''t be read'; end if;
    update public.agreements set answers = answers || jsonb_build_object(p_what, p_value) where id = o.agreement_id and status in ('draft', 'sent', 'parked');
  else raise exception 'That tick couldn''t be read'; end if;
end $$;

create function public.vendor_signup_agree(p_snapshot uuid, p_fee jsonb, p_shown jsonb, p_user_agent text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare o public.signup_opens; ag public.agreements; me public.agreement_people; chain uuid; k text; snap jsonb; remaining int; dl timestamptz; tapped timestamptz := now(); agreed_fee jsonb;
begin
  select chain_id into chain from public.appraisal_snapshots where id = p_snapshot; if chain is null then raise exception 'This page is locked'; end if;
  perform public.share_hold(chain);
  o := public.signup_live(p_snapshot, true); if o.id is null and public.signup_agreed(p_snapshot) is not null then return public.signup_agreed(p_snapshot); end if;   -- tapped again: it only ever counts once
  if o.id is null then raise exception 'This page is locked'; end if;
  select * into ag from public.agreements where id = o.agreement_id for no key update;
  o := public.signup_live(p_snapshot, true); if o.id is null then raise exception 'This page is locked'; end if;   -- looked at again after any wait
  select * into me from public.agreement_people where id = o.person_id;
  if me.signed_at is not null then if public.signup_agreed(p_snapshot) is not null then return public.signup_agreed(p_snapshot); end if; raise exception 'You''ve already signed'; end if;
  agreed_fee := public.fee_pick(ag.config);   -- signup_live: the fee he confirmed, or one of those they are choosing from
  if public.fee_missing(ag.config) is not null or public.signup_unsettled(ag) then raise exception 'Everyone needs to choose the same fee first'; end if;
  if public.fee_pick(p_fee) is distinct from agreed_fee then raise exception 'The fee has changed since this page was opened. Please look at it again'; end if;
  if (p_shown->>'seen') is distinct from public.signup_seen(ag) then raise exception 'The agreement has changed since this page was opened. Please look at it again'; end if;
  if coalesce(ag.legal->>'choice', '') not in ('have', 'waive') then raise exception 'Please answer the legal advice question first'; end if;
  if (p_shown->>'legal_choice') is distinct from (ag.legal->>'choice') then raise exception 'The legal advice answer has changed since this page was opened. Please look at it again'; end if;
  if jsonb_typeof(ag.answers->'guide') is distinct from 'array' or jsonb_typeof(ag.answers->'acks') is distinct from 'array' then raise exception 'Please go through each part of the agreement first'; end if;
  for k in select generate_series(0, 7)::text loop if not (ag.answers->'guide') ? k then raise exception 'Please go through each part of the agreement first'; end if; end loop;
  for k in select generate_series(0, 10)::text loop if not (ag.answers->'acks') ? k then raise exception 'Please tick each item before you agree'; end if; end loop;
  if jsonb_typeof(p_shown) is distinct from 'object' or btrim(coalesce(p_shown->>'button', '')) = '' or length(p_shown::text) > 400000 then raise exception 'That couldn''t be read. Please open the page again'; end if;
  for k in select unnest(array['agency', 'sale_purchase']) loop
    if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_shown->'rea_guides') = 'array' then p_shown->'rea_guides' else '[]'::jsonb end) g where g->>'guide' = k and btrim(coalesce(g->>'version', '')) <> '' and btrim(coalesce(g->>'file', '')) <> '') then
      raise exception 'The Real Estate Authority''s guides didn''t load. Please open the page again'; end if;
  end loop;
  if exists (select 1 from public.agreement_people where agreement_id = ag.id and signed_at is not null) and (p_shown->'confirmed') is distinct from 'true'::jsonb then raise exception 'Please tick that these happened for you too'; end if;
  if me.user_id is not null and me.user_id <> auth.uid() then raise exception 'Signer not found'; end if;
  snap := (p_shown - array['signing_method', 'id_check', 'config', 'answers', 'legal', 'people', 'signer', 'agreement_version', 'agreement_ref', 'tap']) || jsonb_build_object(
    'agreement_version', ag.agreement_version, 'agreement_ref', ag.ref, 'config', ag.config - 'agent_notes', 'answers', ag.answers, 'legal', ag.legal,
    'people', (select jsonb_agg(jsonb_build_object('legal_name', p.legal_name, 'email', p.email) order by p.position) from public.agreement_people p where p.agreement_id = ag.id),
    'signer', jsonb_build_object('name', me.legal_name, 'email', me.email), 'signing_method', 'Agreed by tapping',
    'tap', jsonb_build_object('button', left(p_shown->>'button', 200), 'tapped_at', tapped, 'code_sent_by', 'email', 'code_used_at', public.signin_code_at(), 'opened_at', o.opened_at,
      'where', case o.mode when 'in_person' then 'With Tim, on his device' else 'From their own link' end, 'fee', agreed_fee,
      'summaries', (select coalesce(jsonb_agg(jsonb_build_object('part', x.part, 'gist', x.gist, 'more', x.more) order by x.part), '[]'::jsonb) from public.agreement_summaries x where x.agreement_version = ag.agreement_version and x.checked_at is not null))
      || coalesce((select jsonb_build_object('offered', f.offers, 'chosen', (select jsonb_agg(jsonb_build_object('name', p.legal_name, 'at', f.picks->(p.id::text)->'at', 'how', f.picks->(p.id::text)->'how') order by p.position) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '' and f.picks ? p.id::text))
           from public.signup_offers f where f.agreement_id = ag.id and public.fee_offered(f.offers, agreed_fee)), '{}'::jsonb));
  update public.signup_opens set agreed_at = tapped where id = o.id;   -- first: the signature below is refused without it
  insert into public.signatures (agreement_id, person_id, signer_role, signer_name, image_path, snapshot, snapshot_sha256, user_agent)
    values (ag.id, me.id, 'client', me.legal_name, null, snap, encode(digest(snap::text, 'sha256'), 'hex'), left(p_user_agent, 1000));
  update public.agreement_people set signed_at = tapped where id = me.id;
  perform public.log_event(ag.id, o.email, 'signed', jsonb_build_object('name', me.legal_name, 'method', 'tapped to agree'));
  select count(*) into remaining from public.agreement_people where agreement_id = ag.id and signed_at is null and legal_name <> '';
  if remaining = 0 or ag.status <> 'draft' then update public.agreement_people set user_id = auth.uid() where id = me.id and user_id is null; end if;
  if remaining = 0 then
    dl := public.cooling_off_deadline(tapped, coalesce((ag.config->>'approach') = 'unsolicited', false));
    update public.agreements set status = 'signed', sent_at = coalesce(sent_at, now()), signed_at = tapped, cooling_off_until = dl where id = ag.id;
    perform public.log_event(ag.id, 'system', 'all_signed', jsonb_build_object('cooling_off_until', dl));
    update public.signup_opens set ended_at = now(), ended_why = 'agreed' where agreement_id = ag.id and ended_at is null;
  end if;
  return jsonb_build_object('agreement_id', ag.id, 'remaining', remaining, 'cooling_off_until', dl);
end $$;

create function public.guard_tapped_signature() returns trigger language plpgsql security definer set search_path = public as $$
declare ag public.agreements;
begin
  if new.signer_role = 'client' and exists (select 1 from public.signup_offers where agreement_id = new.agreement_id) then
    select * into ag from public.agreements where id = new.agreement_id;
    if public.signup_unsettled(ag) then raise exception 'The owners haven''t all chosen the same fee yet'; end if;
    if public.fee_pick(new.snapshot->'config') is distinct from public.fee_pick(ag.config) then raise exception 'The fee has changed since this page was opened. Please open it again'; end if;
  end if;
  if (new.snapshot ? 'tap' or coalesce(new.snapshot->>'signing_method', '') ilike '%tapping%')
     and not exists (select 1 from public.signup_opens o where o.agreement_id = new.agreement_id and o.person_id = new.person_id and o.agreed_at = now()) then
    raise exception 'That couldn''t be read. Please open the page again'; end if;
  return new;
end $$;
create trigger signatures_tapped before insert on public.signatures for each row execute function public.guard_tapped_signature();

create function public.ap_blurb_17() returns text language sql immutable set search_path = public as $$ select 'You''re welcome to ask about my fee. Once you''re ready to choose an agent, we''ll sit down with everyone who''s deciding, go through it properly and settle it that day, in writing. You''re welcome to get legal advice first.'::text $$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, $q$ = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new()))$q$, $q$ in (public.ap_blurb_old(), public.ap_blurb_new())
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_17()))$q$);
  d := replace(d, '''look'', 16,', '''look'', 17,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '2595d33b193e104d7ca52486103f9c41' then raise exception '119: appraisal_snapshot_build did not come out as written'; end if;
end $x$;

do $x$ begin
  if exists (select 1 from public.appraisal_views v where jsonb_typeof(v.setup->'priorities'->'qs') is distinct from 'array' and exists (select 1 from public.appraisal_snapshots s where s.appraisal_id = v.id)) then raise exception '119: a sent appraisal has no question list of its own'; end if;
  if exists (select 1 from public.agreements a where a.config->>'aboveType' = 'none' and (a.signed_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null))) then raise exception '119: an agreement is already signed with one set amount'; end if;
end $x$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.ap_pri_set(jsonb)'::regprocedure);
  if (length(d) - length(replace(d, 'Have you met with everyone you planned to?', ''))) <> length('Have you met with everyone you planned to?') or position('Still one or two to see' in d) = 0 then raise exception '119: ap_pri_set is not as expected'; end if;
  execute replace(replace(d, 'Have you met with everyone you planned to?', 'Have you spoken to all the agents you plan to?'), 'Still one or two to see', 'Still one or two to go');
end $x$;

do $x$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('fee_num', 'fee_missing', 'fee_pick', 'fee_put', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'agent_fee_set', 'agent_fee_together', 'vendor_fee_choose', 'agent_signup_settings_save', 'agent_agreement_summary', 'vendor_fee_ask', 'agent_fee_offer',
      'agent_signup_open', 'agent_signup_close', 'signup_code_claim', 'signin_code_at', 'signup_live', 'signup_seen', 'signup_agreed', 'guard_tapped_signature', 'vendor_signup_state', 'vendor_signup_read', 'vendor_signup_tick', 'vendor_signup_agree', 'ap_blurb_17') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    if f::text ~ '^(public\.)?(agent_|vendor_|signup_code_claim)' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $x$;

  -- ── what it leaves alone ──
  if coalesce(( b_agr = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if;
  if coalesce(( b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;
  if coalesce(( b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no event changed'); end if;
  if coalesce(( b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_views = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('fee_num', 'fee_missing', 'fee_pick', 'fee_put', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'agent_fee_set', 'agent_fee_together', 'vendor_fee_choose', 'agent_signup_settings_save', 'agent_agreement_summary', 'vendor_fee_ask', 'agent_fee_offer', 'agent_signup_open', 'agent_signup_close', 'signup_code_claim', 'signin_code_at', 'signup_live', 'signup_seen', 'signup_agreed', 'guard_tapped_signature', 'vendor_signup_state', 'vendor_signup_read', 'vendor_signup_tick', 'vendor_signup_agree', 'appraisal_snapshot_build', 'ap_pri_set', 'ap_blurb_17'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no function that was there changed'); end if;
  -- ap_pri_set changes in two phrases only: put them back, and it is the one that was there
  if coalesce(( b_pri = md5(replace(replace(pg_get_functiondef('public.ap_pri_set(jsonb)'::regprocedure), 'Have you spoken to all the agents you plan to?', 'Have you met with everyone you planned to?'), 'Still one or two to go', 'Still one or two to see')) || coalesce((select proacl::text from pg_proc where oid = 'public.ap_pri_set(jsonb)'::regprocedure), '')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the standard question set changed in its two phrases and nothing else'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('signatures_tapped', 'agreements_offers', 'agreement_people_offers'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public' and tablename not in ('signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like '%signup%' or p.proname like 'fee\_%' or p.proname in ('vendor_fee_ask', 'vendor_fee_choose', 'agent_fee_offer', 'agent_fee_set', 'agent_fee_together', 'signin_code_at', 'agent_agreement_summary')) and has_function_privilege('anon', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call any of it'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('signup_live', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'fee_put', 'signup_agreed', 'guard_tapped_signature', 'signup_seen', 'signin_code_at', 'fee_num', 'fee_missing', 'fee_pick') and has_function_privilege('authenticated', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the inner ones are for the database only'); end if;
  if coalesce(( not exists (select 1 from unnest(array['signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers']) t, unnest(array['insert', 'update', 'delete', 'truncate']) v, unnest(array['anon', 'authenticated']) r where has_table_privilege(r, 'public.' || t, v)) and not exists (select 1 from unnest(array['signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers']) t where has_table_privilege('anon', 'public.' || t, 'select'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody writes the new tables by hand'); end if;
  if coalesce(( (select bool_and(relrowsecurity) and count(*) = 4 from pg_class where oid in ('public.signup_offers'::regclass, 'public.signup_settings'::regclass, 'public.agreement_summaries'::regclass, 'public.signup_opens'::regclass))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('row security is on for each'); end if;

  -- ── the fee's rules, the same as fee-core.js ──
  if coalesce(( public.fee_missing(fee) is null and public.fee_missing('{"flat":"9000","aboveType":"none"}') is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a whole fee'); end if;
  if coalesce(( public.fee_missing('{}') = 'the fee' and public.fee_missing(null) = 'the fee' and public.fee_missing('{"flat":"1"}') = 'the price it covers' and public.fee_missing('{"flat":"1","thr":"2"}') = 'the rate above that price'
    and public.fee_missing('{"flat":"1","thr":"2","aboveType":"amount"}') = 'the amount above that price' and public.fee_missing(fee - 'pct2') = 'the second rate' and public.fee_missing(fee - 'thr2') = 'the price the second rate starts at' and public.fee_missing(fee || '{"thr2":"300000"}') = 'a second price above the first'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what is missing, in words'); end if;
  if coalesce(( public.fee_num('"$1,250.50"') = 1250.50 and public.fee_num('"1.2.3"') = 1.2 and public.fee_num('"."') = 0 and public.fee_num('"abc"') = 0 and public.fee_num('7') = 7 and public.fee_num(null) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('odd figures are read, never an error'); end if;

  -- the shapes with no set amount in them: a percentage of the whole price, and the kicker's two rows
  if coalesce(( public.fee_missing('{"aboveType":"whole","pct":"3"}') is null and public.fee_missing('{"aboveType":"whole","flat":"900"}') = 'the percentage'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a percentage of the whole price'); end if;
  if coalesce(( public.fee_missing('{"aboveType":"split","pct":"1","thr":"400,000","pct2":"9"}') is null and public.fee_missing('{"aboveType":"split","thr":"1","pct2":"9"}') = 'the first percentage'
    and public.fee_missing('{"aboveType":"split","pct":"1","pct2":"9"}') = 'the price it goes up to' and public.fee_missing('{"aboveType":"split","pct":"1","thr":"4"}') = 'the second percentage'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the kicker needs all three'); end if;
  if coalesce(( (select q->>'text' = 'Have you spoken to all the agents you plan to?' and q->'choices' = '["Yes","Still one or two to go"]' from jsonb_array_elements(public.ap_pri_set(null)->'qs') q where q->>'key' = 'pri_met_all')
    and jsonb_array_length(public.ap_pri_set(null)->'qs') = 9 and public.ap_pri_set('{"qs":[{"key":"pri_met_all","text":"RB as sent","type":"choice","choices":["Yes","RB no"]}]}')->'qs'->0->>'text' = 'RB as sent'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the question about other agents, reworded: only what a set with no list of its own starts with'); end if;

  -- ── Tim's own figures and summaries ──
  perform set_config('request.jwt.claims', owner1, true);
  begin execute  $q$select public.agent_signup_settings_save('{}', '{}')$q$; bad := bad || E'\n' || upper('a seller saves his figures') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller saves his figures') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_agreement_summary('v', 0, 'x', '', true)$q$; bad := bad || E'\n' || upper('a seller writes a summary') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller writes a summary') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee); bad := bad || E'\n' || upper('a seller opens the page') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller opens the page') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_offer(%L, %L)', sid, 'rb-owner@example.com'); bad := bad || E'\n' || upper('a seller offers a fee chat') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller offers a fee chat') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  execute 'set local role authenticated';
  if coalesce(( (select count(*) from public.signup_settings) = 0 and (select count(*) from public.agreement_summaries) = 0 and (select count(*) from public.signup_opens) = 0 and (select count(*) from public.signup_offers) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller reads no figure, summary or unlock'); end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_signup_settings_save(fee || '{"thr2":" "}', '{"low":"1","high":"9","from":"80"}');
  if coalesce(( (select usual = public.fee_pick(fee - 'thr2') and kicker = '{"low":"1","high":"9","from":"80"}' from public.signup_settings)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his figures are kept, blanks left out'); end if;
  begin execute  $q$select public.agent_signup_settings_save('{"flat":"1","note":"x"}', '{}')$q$; bad := bad || E'\n' || upper('a field that isn''t a figure of the fee') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a field that isn''t a figure of the fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.agent_agreement_summary((select agreement_version from public.agreements where id = ag), 0, 'RB ticked', 'RB more', true); perform public.agent_agreement_summary((select agreement_version from public.agreements where id = ag), 1, 'RB not ticked', '', false);

  -- ── asking for a fee discussion ──
  perform set_config('request.jwt.claims', owner1, true);
  begin execute  format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"Not sure yet","everyone":true,"choice":true}'); bad := bad || E'\n' || upper('a question left out') || ' WAS ALLOWED'; exception when others then if position('answer each question' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a question left out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":false,"here":[0,7,"rb-other@example.com"]}');
  if coalesce(( j->'yes' = 'false' and (select detail->'here' = '["rb-owner@example.com"]' from public.appraisal_events where id = (j->>'event_id')::bigint)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two yeses are not three'); end if;
  if coalesce(( (select detail->>'when' = 'Within 3 months' from public.appraisal_events where id = (j->>'event_id')::bigint)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('when they''d like to be on the market is kept'); end if;
  begin execute  format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"RB","everyone":true,"choice":true,"ready":true}'); bad := bad || E'\n' || upper('a time that isn''t one of the four') || ' WAS ALLOWED'; exception when others then if position('answer each question' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a time that isn''t one of the four') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":false,"here":[0]}') = j), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same again is the same request'); end if;
  j := public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":true,"yes":false}'); if coalesce(( j->'yes' = 'true' and public.appraisal_event_mine((j->>'event_id')::bigint)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('three yeses'); end if;
  if coalesce(( public.vendor_signup_state(sid) - 'names' = '{"open":false,"id":null,"code":false,"ends_at":null,"agreed":null}' and jsonb_array_length(public.vendor_signup_state(sid)->'names') = 2 and public.vendor_signup_state(sid)::text !~ '@'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('three yeses open nothing, and it names who it was sent to, no emails'); end if;
  perform set_config('request.jwt.claims', stranger, true);
  begin execute  format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":true}'); bad := bad || E'\n' || upper('someone it wasn''t sent to asks') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone it wasn''t sent to asks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── the lock ──
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(( public.agent_fee_offer(sid, 'RB-owner@example.com') is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim offers one himself'); end if;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', '{}'); bad := bad || E'\n' || upper('opened with no fee') || ' WAS ALLOWED'; exception when others then if position('Fill in the fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened with no fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreements set config = config || fee where id = ag;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee || '{"pct":"3"}'); bad := bad || E'\n' || upper('opened on another fee than his screen shows') || ' WAS ALLOWED'; exception when others then if position('has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened on another fee than his screen shows') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag2, px, 'distance', fee); bad := bad || E'\n' || upper('another home''s agreement') || ' WAS ALLOWED'; exception when others then if position('isn''t for this home' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another home''s agreement') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, px, 'distance', fee); bad := bad || E'\n' || upper('someone who isn''t on it') || ' WAS ALLOWED'; exception when others then if position('name and email' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone who isn''t on it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_signup_open(sid, ag, p1, 'distance', fee); oid1 := (j->>'id')::uuid;
  if coalesce(( (j->>'ends_at')::timestamptz = (j->>'opened_at')::timestamptz + interval '1 hour'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an hour at most'); end if;
  perform set_config('request.jwt.claims', stale, true);
  if coalesce(( public.vendor_signup_state(sid)->'open' = 'true' and public.vendor_signup_state(sid)->'code' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old sign-in is asked for its code'); end if;
  begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('an old sign-in reads the page') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old sign-in reads the page') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'legal', '"have"'); bad := bad || E'\n' || upper('an old sign-in ticks') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old sign-in ticks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('an old sign-in agrees') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old sign-in agrees') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', (owner1::jsonb - 'amr')::text, true); begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('no sign-in time at all') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sign-in time at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', replace(owner1, '"otp"', '"password"'), true); begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('a password isn''t the emailed code') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a password isn''t the emailed code') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); if coalesce(( public.vendor_signup_state(sid)->'open' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('open for one owner is not open for another'); end if; begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('the other owner reads it') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other owner reads it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', stranger, true); if coalesce(( public.vendor_signup_state(sid) = '{"open":false,"id":null,"code":false,"ends_at":null,"names":null,"agreed":null}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone holding the link hears only that it is locked'); end if; begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('someone holding the link reads it') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone holding the link reads it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.signup_code_claim(%L)', oid1); bad := bad || E'\n' || upper('someone holding the link asks for a code') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone holding the link asks for a code') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); begin execute  format('select public.signup_code_claim(%L)', oid1); bad := bad || E'\n' || upper('the other owner asks for this one''s code') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other owner asks for this one''s code') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', stale, true); if coalesce(( public.signup_code_claim(oid1) = '{"email":"rb-owner@example.com","name":"Robin","address":"9 Rbhome Street, Rbvale"}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a code goes to that owner''s own email'); end if;
  begin execute  format('select public.signup_code_claim(%L)', oid1); bad := bad || E'\n' || upper('two codes at once') || ' WAS ALLOWED'; exception when others then if position('wait a few seconds' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two codes at once') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.signup_opens set codes = 6, code_at = null where id = oid1; begin execute  format('select public.signup_code_claim(%L)', oid1); bad := bad || E'\n' || upper('codes without end') || ' WAS ALLOWED'; exception when others then if position('a lot of codes' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('codes without end') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; update public.signup_opens set codes = 0 where id = oid1;
  perform set_config('request.jwt.claims', agent, true); if coalesce(( public.signup_code_claim(oid1)->>'email' = 'rb-owner@example.com'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim asks for it when they are beside him'); end if;
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_signup_read(sid);
  if coalesce(( j->'fee' = public.fee_pick(fee) and j->'agreement'->>'id' = ag::text and jsonb_array_length(j->'summaries') = 1 and j->'summaries'->0->>'gist' = 'RB ticked' and position('RB private' in j::text) = 0 and jsonb_array_length(j->'people') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the page: the fee, the agreement, only the ticked summary, and never his private notes'); end if;
  if coalesce(( position('rb-other@example.com' in j::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody else''s email is on it'); end if;
  if coalesce(( not exists (select 1 from public.claim_my_agreements())), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft is still not theirs to open anywhere else'); end if;
  perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_close(oid1);
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.signup_code_claim(%L)', oid1); bad := bad || E'\n' || upper('no code once it is locked') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no code once it is locked') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('locked by Tim') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('locked by Tim') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_signup_open(sid, ag, p1, 'distance', fee); oid1 := (j->>'id')::uuid; update public.signup_opens set opened_at = opened_at - interval '61 minutes', ends_at = ends_at - interval '61 minutes' where id = oid1;
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('after the hour') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('after the hour') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_signup_open(sid, ag, p1, 'distance', fee); if coalesce(( (select count(*) = 1 from public.signup_opens where email = 'rb-owner@example.com' and ended_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one open page for each person'); end if;
  update public.agreements set config = config || '{"pct":"2.5"}' where id = ag; perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('a fee he changed since is never shown until he opens it again') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fee he changed since is never shown until he opens it again') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreements set config = config || fee where id = ag;

  -- ── agreeing ──
  perform set_config('request.jwt.claims', owner1, true); seen := public.vendor_signup_read(sid)->>'seen';
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('agreed without the mark of what was shown') || ' WAS ALLOWED'; exception when others then if position('agreement has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed without the mark of what was shown') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  shown := shown || jsonb_build_object('seen', seen, 'legal_choice', 'waive');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('agreed before the legal advice question') || ' WAS ALLOWED'; exception when others then if position('legal advice' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed before the legal advice question') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_signup_tick(sid, 'legal', '"waive"');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('agreed before the parts') || ' WAS ALLOWED'; exception when others then if position('each part' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed before the parts') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_signup_tick(sid, 'guide', '["0","1","2","3","4","5","6","7"]'); perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9"]');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('agreed with a tick missing') || ' WAS ALLOWED'; exception when others then if position('tick each item' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed with a tick missing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'acks', '["99"]'); bad := bad || E'\n' || upper('a tick that isn''t one') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tick that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'config', '{"flat":"1"}'); bad := bad || E'\n' || upper('anything else on the agreement') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('anything else on the agreement') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee || '{"flat":"1"}', shown, 'RB'); bad := bad || E'\n' || upper('agreed to another fee') || ' WAS ALLOWED'; exception when others then if position('fee has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed to another fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( (select status = 'draft' from public.agreements where id = ag) and not exists (select 1 from public.signatures where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing was signed or sent on the way'); end if;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"legal_choice":"have"}', 'RB'); bad := bad || E'\n' || upper('another owner''s legal advice answer') || ' WAS ALLOWED'; exception when others then if position('legal advice answer has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another owner''s legal advice answer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"}]}', 'RB'); bad := bad || E'\n' || upper('one guide never loaded') || ' WAS ALLOWED'; exception when others then if position('guides didn' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one guide never loaded') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"},{"guide":"sale_purchase","version":" ","file":"b.pdf"}]}', 'RB'); bad := bad || E'\n' || upper('a guide with no edition') || ' WAS ALLOWED'; exception when others then if position('guides didn' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a guide with no edition') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreements set config = config || '{"ask":"1"}' where id = ag; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('a term changed since it was opened') || ' WAS ALLOWED'; exception when others then if position('agreement has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a term changed since it was opened') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; update public.agreements set config = config - 'ask' where id = ag;
  update public.agreement_summaries set gist = 'RB other' where gist = 'RB ticked'; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('a summary changed since it was opened') || ' WAS ALLOWED'; exception when others then if position('agreement has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a summary changed since it was opened') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; update public.agreement_summaries set gist = 'RB ticked' where gist = 'RB other';
  update public.agreements set config = config || '{"agent_notes":"RB newer"}' where id = ag; if coalesce(( public.vendor_signup_read(sid)->>'seen' = seen), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his private note isn''t a change to them'); end if;
  j := public.vendor_signup_agree(sid, fee, shown, 'RB device');
  perform set_config('request.jwt.claims', owner2, true); perform public.claim_my_agreements(); execute 'set local role authenticated';
  if coalesce(( not exists (select 1 from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the agreement stays shut to the next owner after the first agrees'); end if; if coalesce(( not exists (select 1 from public.signatures where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('so do its signatures'); end if; if coalesce(( not exists (select 1 from public.agreement_people where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and its people'); end if;
  execute 'reset role'; if coalesce(( (select user_id is null from public.agreement_people where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and it isn''t theirs yet'); end if; begin execute  format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x.png', '{}', 'RB'); bad := bad || E'\n' || upper('nor by the other way of signing') || ' WAS ALLOWED'; exception when others then if position('Not your agreement' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor by the other way of signing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( (j->>'remaining')::int = 1 and (select status = 'draft' and sent_at is null and signed_at is null from public.agreements where id = ag) and (select signed_at is not null and user_id is null from public.agreement_people where id = p1) and (select signed_at is null from public.agreement_people where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one agreed, one to go'); end if;
  select snapshot into snap from public.signatures where agreement_id = ag;
  if coalesce(( snap->>'signing_method' = 'Agreed by tapping' and snap->'config'->>'flat' = '10,000' and not (snap->'config' ? 'agent_notes') and snap->'tap'->>'button' = 'I agree and sign' and not (snap->'tap' ? 'x') and snap->'tap'->>'code_sent_by' = 'email' and (snap->'tap'->>'code_used_at') is not null and snap->'front_page'->>'rb' = 'words' and jsonb_array_length(snap->'tap'->'summaries') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sealed from the database, never from the page'); end if;
  if coalesce(( (select image_path is null and signer_name = 'Robin Rbowner' and snapshot_sha256 = encode(extensions.digest(snapshot::text, 'sha256'), 'hex') from public.signatures where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no drawing, and the seal matches'); end if;
  if coalesce(( (public.vendor_signup_state(sid)->'agreed'->>'remaining')::int = 1 and public.vendor_signup_state(sid)->'open' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their page, still open, says they have agreed'); end if;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-3', pid, '9 Rbhome Street, Rbvale', fee, 'draft') returning id into ag3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p3;
  select id into oid1 from public.signup_opens where agreement_id = ag and email = 'rb-owner@example.com' and ended_at is null; update public.signup_opens set ended_at = now() where id = oid1;
  insert into public.signup_opens (chain_id, snapshot_id, property_id, agreement_id, person_id, email, mode, fee, opened_by, ends_at) select chain_id, snapshot_id, property_id, ag3, p3, x.email, x.mode, x.fee, x.opened_by, now() + interval '30 minutes' from public.signup_opens x where id = oid1;
  if coalesce(( public.vendor_signup_state(sid)->'agreed' = 'null' and public.vendor_signup_state(sid)->'open' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a page opened for a newer agreement comes before the one they agreed to'); end if;
  delete from public.agreements where id = ag3; if coalesce(( public.vendor_signup_state(sid)->'open' = 'false' and public.vendor_signup_state(sid)->'agreed'->>'agreement_id' = ag::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with it shut, agreed again'); end if; update public.signup_opens set ended_at = null where id = oid1;
  if coalesce(( public.vendor_signup_agree(sid, fee, shown, 'RB') = jsonb_build_object('agreement_id', ag, 'remaining', 1, 'cooling_off_until', null, 'already', true) and (select count(*) = 1 from public.signatures where agreement_id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tapped twice counts once, and says what is left'); end if;
  execute 'set local role authenticated'; if coalesce(( not exists (select 1 from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft isn''t tied to the first owner''s sign-in, so nothing else of it opens'); end if; execute 'reset role';
  begin execute  format('update public.agreements set config = config || %L where id = %L', '{"pct":"9"}', ag); bad := bad || E'\n' || upper('the fee changed after someone agreed') || ' WAS ALLOWED'; exception when others then if position('can no longer be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fee changed after someone agreed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.signatures set signer_name = %L where agreement_id = %L', 'x', ag); bad := bad || E'\n' || upper('a signature changed') || ' WAS ALLOWED'; exception when others then if position('' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a signature changed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); if coalesce(( (select legal->>'choice' = 'waive' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the legal choice is fixed once anyone has agreed'); end if;
  perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_open(sid, ag, p2, 'in_person', fee); begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee); bad := bad || E'\n' || upper('opened for someone who has agreed') || ' WAS ALLOWED'; exception when others then if position('already signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened for someone who has agreed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); shown := shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('the next owner leans on the first one''s ticks') || ' WAS ALLOWED'; exception when others then if position('happened for you too' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next owner leans on the first one''s ticks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.vendor_signup_agree(sid, fee, shown || '{"confirmed":true}', 'RB device');
  if coalesce(( (j->>'remaining')::int = 0 and (j->>'cooling_off_until') is not null and (select status = 'signed' and sent_at is not null and signed_at is not null from public.agreements where id = ag) and not exists (select 1 from public.signup_opens where agreement_id = ag and ended_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('everyone has agreed: signed, with its day to cool off'); end if;
  if coalesce(( exists (select 1 from public.signatures where person_id = p2 and snapshot->'confirmed' = 'true')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their own word is sealed with it'); end if;
  if coalesce(( public.vendor_signup_agree(sid, fee, shown || '{"confirmed":true}', 'RB') @> jsonb_build_object('agreement_id', ag, 'remaining', 0, 'already', true) and (select count(*) = 2 from public.signatures where agreement_id = ag) and (public.vendor_signup_state(sid)->'agreed'->>'remaining')::int = 0 and public.vendor_signup_state(sid)->'open' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the last owner''s tap sent again, its reply lost: still agreed, never locked'); end if;
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); if coalesce(( (select legal->>'choice' = 'waive' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a tick sent with it changes nothing'); end if;
  perform set_config('request.jwt.claims', stranger, true); if coalesce(( public.vendor_signup_state(sid)->'agreed' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody else is told anyone agreed'); end if; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'); bad := bad || E'\n' || upper('nor can tap') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor can tap') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); perform public.claim_my_agreements(); if coalesce(( (select user_id = u[1] from public.agreement_people where id = p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first owner''s is theirs once everyone has agreed'); end if;
  begin execute  format('insert into public.signatures (agreement_id, person_id, signer_role, signer_name, snapshot, snapshot_sha256) values (%L, %L, %L, %L, %L, %L)', ag2, px, 'client', 'RB', '{"signing_method":"Agreed by tapping","tap":{"code_used_at":"x"}}', 'x'); bad := bad || E'\n' || upper('a signature saying it was tapped when it wasn''t') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a signature saying it was tapped when it wasn''t') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( exists (select 1 from public.signatures where person_id = p2 and snapshot->'tap'->>'where' = 'With Tim, on his device')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('in person is said so'); end if;
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_signup_read(%L)', sid); bad := bad || E'\n' || upper('locked once it is signed') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('locked once it is signed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  -- ── more than one fee to choose from (a second agreement for the same home) ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-4', pid, '9 Rbhome Street, Rbvale', '{"agent_notes":"RB private","ask":"1"}'::jsonb || fee, 'draft') returning id into ag3;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p4;
  two := '{"offers":[{"aboveType":"whole","pct":"3","min":"9000"},{"aboveType":"split","pct":"1","thr":"400,000","pct2":"9","min":"9000"}]}'; fa := two->'offers'->0; fb := two->'offers'->1;
  j := public.agent_signup_open(sid, ag3, p3, 'distance', fee); at0 := (select updated_at from public.agreements where id = ag3);
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0 - interval '1 second', two); bad := bad || E'\n' || upper('fees set on an old look at the agreement') || ' WAS ALLOWED'; exception when others then if position('changed somewhere else' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('fees set on an old look at the agreement') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_set(two, '{offers,1,pct2}', '" "')); bad := bad || E'\n' || upper('one of them not finished') || ' WAS ALLOWED'; exception when others then if position('Fill in the second percentage first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one of them not finished') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_build_object('offers', jsonb_build_array(fa, fa))); bad := bad || E'\n' || upper('the same fee twice') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same fee twice') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_set(two, '{offers,1,min}', '"1"')); bad := bad || E'\n' || upper('two different minimums') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two different minimums') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, fa || '{"note":"x"}'); bad := bad || E'\n' || upper('a word that isn''t a figure of the fee') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word that isn''t a figure of the fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, '{"offers":[]}'); bad := bad || E'\n' || upper('none at all') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('none at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag, (select updated_at from public.agreements where id = ag), two); bad := bad || E'\n' || upper('offered on one everyone has signed') || ' WAS ALLOWED'; exception when others then if position('can no longer be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('offered on one everyone has signed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, two); bad := bad || E'\n' || upper('a seller sets the fees') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller sets the fees') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fa); bad := bad || E'\n' || upper('a seller chooses for everyone') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller chooses for everyone') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_fee_choose(%L, %L)', sid, fee); bad := bad || E'\n' || upper('a choice where there''s one fee') || ' WAS ALLOWED'; exception when others then if position('isn''t one of those offered' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a choice where there''s one fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_fee_set(ag3, at0, two); at0 := (j->>'updated_at')::timestamptz;
  if coalesce(( j->'config' = '{"agent_notes":"RB private","ask":"1"}' and (select offers = two->'offers' and picks = '{}' from public.signup_offers where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('offering a few takes the one fee off, and nothing else'); end if;
  if coalesce(( not exists (select 1 from public.signup_opens where agreement_id = ag3 and ended_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and any page open on the old one is shut'); end if;
  begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag3, p3, 'distance', fa); bad := bad || E'\n' || upper('opened as if there were one') || ' WAS ALLOWED'; exception when others then if position('has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened as if there were one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.agent_signup_open(sid, ag3, p3, 'distance', two); perform public.agent_signup_open(sid, ag3, p4, 'distance', two);
  perform set_config('request.jwt.claims', stale, true); if coalesce(( not (public.vendor_signup_state(sid) ? 'mark') and public.vendor_signup_state(sid)->'code' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no fee, and no mark, before their code'); end if; begin execute  format('select public.vendor_fee_choose(%L, %L)', sid, fa); bad := bad || E'\n' || upper('an old sign-in chooses') || ' WAS ALLOWED'; exception when others then if position('locked' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old sign-in chooses') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_signup_read(sid); k := public.vendor_signup_state(sid)->>'mark';
  if coalesce(( j->'offers' = two->'offers' and j->'fee' = 'null' and j->'mine' = 'null' and j->'others' = jsonb_build_array(jsonb_build_object('id', p4, 'chosen', false, 'same', false)) and position('RB private' in j::text) = 0 and k is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they see each fee, and that nobody has chosen'); end if;
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); perform public.vendor_signup_tick(sid, 'guide', '["0","1","2","3","4","5","6","7"]'); perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]');
  shown := shown || jsonb_build_object('seen', j->>'seen', 'legal_choice', 'have');
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown, 'RB'); bad := bad || E'\n' || upper('agreed before anyone chose') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed before anyone chose') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_fee_choose(%L, %L)', sid, fa || '{"pct":"1"}'); bad := bad || E'\n' || upper('a fee that wasn''t offered') || ' WAS ALLOWED'; exception when others then if position('isn''t one of those offered' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fee that wasn''t offered') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_fee_choose(sid, fa); j := public.vendor_signup_read(sid);
  if coalesce(( j->'mine' = fa and j->'fee' = 'null' and (select public.fee_pick(config) = '{}' from public.agreements where id = ag3) and public.vendor_signup_state(sid)->>'mark' <> k), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one has chosen: the agreement still has no fee'); end if;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); bad := bad || E'\n' || upper('agreed before the other owner chose') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed before the other owner chose') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); perform public.vendor_fee_choose(sid, fb); j := public.vendor_signup_read(sid);
  if coalesce(( j->'others' = jsonb_build_array(jsonb_build_object('id', p3, 'chosen', true, 'same', false)) and j->'fee' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a different one: told so, never which'); end if; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); bad := bad || E'\n' || upper('agreed on different ones') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed on different ones') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_choose(sid, fb); j := public.vendor_signup_read(sid);
  if coalesce(( j->'fee' = fb and (select public.fee_pick(config) = fb and config->>'ask' = '1' and status = 'draft' from public.agreements where id = ag3) and j->'others'->0->'same' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('all the same: it goes on the agreement'); end if;
  update public.agreements set config = public.fee_put(config, '{}') where id = ag3; if coalesce(( public.vendor_signup_read(sid)->'fee' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off again by an old page: nobody can agree to it'); end if; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'), 'RB'); bad := bad || E'\n' || upper('agreed with no fee on it') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed with no fee on it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.vendor_fee_choose(sid, fb); if coalesce(( public.vendor_signup_read(sid)->'fee' = fb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('chosen once more, it is back'); end if;
  perform public.vendor_fee_choose(sid, fa); if coalesce(( (select public.fee_pick(config) = '{}' from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change of mind takes it off again'); end if; perform public.vendor_fee_choose(sid, fb); perform public.vendor_fee_choose(sid, fb);
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3) returning id into px; j := public.vendor_signup_read(sid);
  if coalesce(( j->'fee' = 'null' and jsonb_array_length(j->'others') = 2 and (select public.fee_pick(config) = '{}' from public.agreements where id = ag3) and public.vendor_signup_state(sid)->>'mark' <> k), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner added since hasn''t chosen: the fee comes off, and the choice is on again'); end if;
  begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); bad := bad || E'\n' || upper('agreed before the new owner chose') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed before the new owner chose') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  k := public.vendor_signup_state(sid)->>'mark'; delete from public.agreement_people where id = px; if coalesce(( public.vendor_signup_read(sid)->'fee' = fb and public.vendor_signup_state(sid)->>'mark' <> k), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off again: the rest had all chosen, so it is back, and their page is told'); end if;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, '', '', 3) returning id into px; if coalesce(( public.vendor_signup_read(sid)->'fee' = fb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a row with no name yet is nobody'); end if; update public.agreement_people set legal_name = 'Rb Third' where id = px; if coalesce(( public.vendor_signup_read(sid)->'fee' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('until it has one'); end if; delete from public.agreement_people where id = px;
  -- one of the fees put there by an old page, and part of one he is typing: neither is settled, neither is shown
  update public.agreements set config = public.fee_put(config, fa) where id = ag3; j := public.vendor_signup_read(sid); if coalesce(( j->'fee' = 'null' and public.fee_pick(j->'agreement'->'config') = '{}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one of them they didn''t choose is not the fee'); end if; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); bad := bad || E'\n' || upper('nor agreed to') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor agreed to') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('update public.agreements set status = ''sent'' where id = %L', ag3); bad := bad || E'\n' || upper('nor sent to be signed') || ' WAS ALLOWED'; exception when others then if position('haven''t all chosen' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor sent to be signed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.agreements set config = public.fee_put(config, '{"aboveType":"split","pct":"77"}') where id = ag3; j := public.vendor_signup_read(sid); if coalesce(( j->'fee' = 'null' and position('77' in (j->'agreement'->'config')::text) = 0 and (select config->>'pct' = '77' from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('part of a fee Tim is typing never reaches them'); end if;
  perform public.vendor_fee_choose(sid, fb); if coalesce(( (select public.fee_pick(config) = '{"aboveType":"split","pct":"77"}' from public.agreements where id = ag3) and public.vendor_signup_read(sid)->'fee' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and an owner''s tap leaves it as he typed it'); end if;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3) returning id into px; delete from public.agreement_people where id = px; if coalesce(( (select config->>'pct' = '77' from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and so does an owner added or taken off'); end if;
  update public.agreements set config = public.fee_put(config, '{"aboveType":"pct","thr":"250000"}') where id = ag3; perform public.vendor_fee_choose(sid, fb); if coalesce(( (select public.fee_pick(config) = fb from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what his page fills in by itself is no fee of his'); end if;
  update public.agreements set config = public.fee_put(config, '{"min":"12,000"}') where id = ag3; update public.agreement_people set legal_name = legal_name where id = p4; perform public.vendor_fee_choose(sid, fb); if coalesce(( (select public.fee_pick(config) = '{"min":"12,000"}' from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a minimum typed first is his too'); end if; update public.agreements set config = public.fee_put(config, fb) where id = ag3;
  -- the same row, somebody else
  begin update public.agreement_people set legal_name = 'Rb New', email = 'rb-new@example.com' where id = p4; if coalesce(( public.vendor_signup_read(sid)->'fee' = 'null' and not (select picks ? p4::text from public.signup_offers where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner changed for another hasn''t chosen'); end if; begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'), 'RB'); bad := bad || E'\n' || upper('and nobody agrees until they have') || ' WAS ALLOWED'; exception when others then if position('choose the same fee first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nobody agrees until they have') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; raise exception 'back'; exception when others then if sqlerrm <> 'back' then if coalesce(( false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner changed for another: ' || sqlerrm); end if; end if; end;
  update public.agreement_people set phone = '1', legal_name = legal_name || ' ' where id = p4; if coalesce(( public.vendor_signup_read(sid)->'fee' = fb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a phone number, or a space, changes nothing'); end if; update public.agreement_people set legal_name = btrim(legal_name) where id = p4;
  -- once it has gone out the fee is fixed, for an owner added since too
  begin update public.agreements set status = 'sent' where id = ag3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3); j := public.vendor_signup_read(sid); if coalesce(( j->'fee' = fb and public.fee_pick(j->'agreement'->'config') = fb and not (j ? 'offers')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('gone out, and an owner added: the one fee, in full, and nothing to choose'); end if;
    j := public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); if coalesce(( (select jsonb_array_length(snapshot->'tap'->'chosen') = 2 from public.signatures where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they can agree to it, and only those who chose are sealed as choosing'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then if coalesce(( false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('gone out, and an owner added: ' || sqlerrm); end if; end if; end;
  update public.agreements set config = config || '{"pct2":"8"}' where id = ag3; if coalesce(( public.vendor_signup_state(sid)->'open' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fee Tim types himself is the fee: the choice shuts'); end if; update public.agreements set config = public.fee_put(config, fb) where id = ag3;
  -- together, on his device: an owner who chose it for themselves keeps their own, and one who chose another is said first
  perform set_config('request.jwt.claims', agent, true); at0 := (select updated_at from public.agreements where id = ag3);
  begin execute  format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fee); bad := bad || E'\n' || upper('together, on one that isn''t offered') || ' WAS ALLOWED'; exception when others then if position('isn''t one of those offered' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('together, on one that isn''t offered') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0 - interval '1 second', fb); bad := bad || E'\n' || upper('together, on an old look at it') || ' WAS ALLOWED'; exception when others then if position('changed somewhere else' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('together, on an old look at it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fa); bad := bad || E'\n' || upper('together, over what somebody chose themselves') || ' WAS ALLOWED'; exception when others then if position('chose a different one' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('together, over what somebody chose themselves') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_fee_together(%L, %L, %L, null)', ag3, at0, fa); bad := bad || E'\n' || upper('and with nothing said either way') || ' WAS ALLOWED'; exception when others then if position('chose a different one' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and with nothing said either way') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_fee_together(ag3, at0, fa, true); if coalesce(( public.fee_pick(j->'config') = fa and (select picks->(p3::text)->>'how' = 'together' from public.signup_offers where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('told, and tapped again: it is changed'); end if; perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_choose(sid, fb); perform set_config('request.jwt.claims', agent, true);
  update public.signup_offers set picks = picks - p4::text where agreement_id = ag3; update public.agreements set config = public.fee_put(config, '{}') where id = ag3;
  -- by hand, before it is settled
  update public.agreements set answers = answers || '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"]}', legal = '{"choice":"have"}' where id = ag3; begin execute  format('select public.agent_sign_in_person(%L, %L, %L, %L, %L)', ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', '{"config":{}}', 'RB'); bad := bad || E'\n' || upper('signed by hand on Tim''s device with no fee') || ' WAS ALLOWED'; exception when others then if position('haven''t all chosen' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signed by hand on Tim''s device with no fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_fee_together(ag3, (select updated_at from public.agreements where id = ag3), fb, false);
  if coalesce(( public.fee_pick(j->'config') = fb and (select picks->(p3::text)->>'how' = 'own' and picks->(p4::text)->>'how' = 'together' from public.signup_offers where agreement_id = ag3) and not exists (select 1 from public.signatures where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('together: on the agreement for them all'); end if;
  begin execute  format('select public.agent_sign_in_person(%L, %L, %L, %L, %L)', ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', jsonb_build_object('config', fa, 'id_check', jsonb_build_object('type', 'none', 'warned', true, 'by', 'RB', 'at', now(), 'note', 'Signed in person without an identity check')), 'RB'); bad := bad || E'\n' || upper('signed by hand on a page showing another fee') || ' WAS ALLOWED'; exception when others then if position('fee has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signed by hand on a page showing another fee') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_sign_in_person(ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', jsonb_build_object('config', fb, 'id_check', jsonb_build_object('type', 'none', 'warned', true, 'by', 'RB', 'at', now(), 'note', 'Signed in person without an identity check')), 'RB'); if coalesce(( exists (select 1 from public.signatures where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by hand once it is settled, as ever'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then if coalesce(( false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by hand once it is settled: ' || sqlerrm); end if; end if; end;
  perform set_config('request.jwt.claims', owner1, true); shown := shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'); begin execute  format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown, 'RB'); bad := bad || E'\n' || upper('agreed to the one not chosen') || ' WAS ALLOWED'; exception when others then if position('fee has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed to the one not chosen') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.vendor_signup_agree(sid, fb, shown, 'RB'); if coalesce(( (j->>'remaining')::int = 1 and (select public.fee_pick(snapshot->'config') = fb and snapshot->'tap'->'fee' = fb and snapshot->'tap'->'offered' = two->'offers' and jsonb_array_length(snapshot->'tap'->'chosen') = 2 and snapshot->'tap'->'chosen'->1->>'how' = 'together' from public.signatures where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed, with what was offered and who chose it sealed beside the fee'); end if;
  perform set_config('request.jwt.claims', owner2, true); begin execute  format('select public.vendor_fee_choose(%L, %L)', sid, fa); bad := bad || E'\n' || upper('changed after someone agreed') || ' WAS ALLOWED'; exception when others then if position('fee is fixed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed after someone agreed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; perform set_config('request.jwt.claims', agent, true);
  begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, (select updated_at from public.agreements where id = ag3), fa); bad := bad || E'\n' || upper('Tim changes it after someone agreed') || ' WAS ALLOWED'; exception when others then if position('fee is fixed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim changes it after someone agreed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.agent_fee_together(%L, %L, %L, false)', ag3, (select updated_at from public.agreements where id = ag3), fa); bad := bad || E'\n' || upper('or chooses for them') || ' WAS ALLOWED'; exception when others then if position('is fixed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('or chooses for them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin update public.agreement_people set legal_name = 'Rb New', email = 'rb-new@example.com' where id = p4; if coalesce(( not (select picks ? p4::text from public.signup_offers where agreement_id = ag3) and (select public.fee_pick(config) = fb from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed for another after the first agreed: the choice was never theirs, and the fee stays'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then if coalesce(( false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed for another after the first agreed: ' || sqlerrm); end if; end if; end;
  -- the second owner's turn: opened again after the first agreed, there is one fee, and it is the one they chose
  if coalesce(( (select ended_at is null from public.signup_opens where agreement_id = ag3 and person_id = p4 order by opened_at desc limit 1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first has agreed: the page open to the second stays open'); end if; begin execute  format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag3, p4, 'in_person', two); bad := bad || E'\n' || upper('opened for the second as if still choosing') || ' WAS ALLOWED'; exception when others then if position('has changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('opened for the second as if still choosing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_signup_read(sid); if coalesce(( j->'fee' = fb and not (j ? 'offers')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and shows the one fee, with nothing to choose'); end if;
  begin perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_open(sid, ag3, p4, 'in_person', fb); perform set_config('request.jwt.claims', owner2, true); j := public.vendor_signup_read(sid);
    perform public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('confirmed', true, 'seen', j->>'seen'), 'RB'); if coalesce(( j->'fee' = fb and (select status = 'signed' from public.agreements where id = ag3) and (select snapshot->'tap'->'offered' = two->'offers' and snapshot->'tap'->'fee' = fb from public.signatures where agreement_id = ag3 and person_id = p4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the second owner''s turn on his device'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then if coalesce(( false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the second owner''s turn on his device: ' || sqlerrm); end if; end if; end;
  perform set_config('request.jwt.claims', owner2, true); perform public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('confirmed', true, 'seen', public.vendor_signup_read(sid)->>'seen'), 'RB'); if coalesce(( (select status = 'signed' and public.fee_pick(config) = fb from public.agreements where id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the last owner agrees to the same'); end if;
  if coalesce(( not exists (select 1 from public.signatures where agreement_id = ag and (snapshot->'tap' ? 'offered' or snapshot->'tap' ? 'chosen'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an agreement with one fee is sealed as it always was'); end if;
  -- one fee again: the choice is gone
  perform set_config('request.jwt.claims', agent, true); insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-5', pid, '9 Rbhome Street, Rbvale', '{}', 'draft') returning id into ag3; perform public.agent_fee_set(ag3, (select updated_at from public.agreements where id = ag3), two); j := public.agent_fee_set(ag3, (select updated_at from public.agreements where id = ag3), fa);
  if coalesce(( j->'config' = fa and not exists (select 1 from public.signup_offers where agreement_id = ag3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('back to one fee: nothing is left of the others'); end if;
  update public.agreements set status = 'sent' where id = ag3; begin execute  format('select public.agent_fee_set(%L, %L, %L)', ag3, (select updated_at from public.agreements where id = ag3), two); bad := bad || E'\n' || upper('a few fees on one that has gone out') || ' WAS ALLOWED'; exception when others then if position('needs one fee' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a few fees on one that has gone out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── the fee never travels ──
  perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( not exists (select 1 from public.appraisal_snapshots where content::text like '%77,777%') and position('77,777' in public.vendor_appraisal_read(sid, null)::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his private figure is in no sent copy'); end if;

  -- ── the closing words, look 17 ──
  perform set_config('request.jwt.claims', agent, true); insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select property_id, 'RB three', address, prepared_for, 'draft', td, setup, fields, sections from public.appraisal_views where id = (select appraisal_id from public.appraisal_snapshots where id = sid) returning id into aid2;
  j := public.appraisal_snapshot_build(aid2, '{}')->'content'; if coalesce(( j->'look' = '17'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a copy is sealed at look 17'); end if;
  foreach k in array array[public.ap_blurb_old(), public.ap_blurb_new(), 'RB his own words'] loop
    update public.appraisal_views set sections = (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(sections) x where x->>'type' <> 'closer') || jsonb_build_array(jsonb_build_object('type', 'closer', 'heading', 'H', 'feeBlurb', k, 'button', case when k like 'RB%' then 'RB button' else public.ap_closer_button_16() end, 'signoff', 'S')) where id = aid2;
    select x into j from jsonb_array_elements(public.appraisal_snapshot_build(aid2, '{}')->'content'->'sections') x where x->>'type' = 'closer';
    if coalesce(( j->>'feeBlurb' = case when k like 'RB%' then k else public.ap_blurb_17() end and j->>'button' = case when k like 'RB%' then 'RB button' else public.ap_closer_button_16() end), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the closing words: ' || left(k, 12)); end if;
  end loop;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
