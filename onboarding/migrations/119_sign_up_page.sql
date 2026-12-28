-- 119 (taken after 118): the appraisal's sign-up page: Tim's usual fee kept private, a seller's request for a fee discussion, the one-hour unlock, and
-- tapping to agree (part 3 of the appraisal set-up). Tim, 28 December 2026, 8:23pm to 8:42pm NZDT (the rules, and "Yes, all three"), 8:47pm by card "Build
-- all three, in order", 8:58pm sign "through tapping a button", 9:01pm to 9:09pm (the fee), 9:23pm (his answers). Notes: SIGNUP-PLAN.md.
-- NOT applied. Tests: tests/sign-up-rollback.js. Undo: 119_sign_up_page_undo.sql.
--
-- One question in the standard Your priorities set is worded again (Tim, 7:49am, 29 December 2026; section 8): only what a set with no list of its own starts with.
-- Nothing here changes a stored row, or how an agreement is signed by hand (006, 007).
--   signup_settings       one row, Tim's alone: his usual fee and the kicker's starting figures. No figure is in this file: he types them in the portal
--   agreement_summaries   the short summary of each part of one agreement version. A seller sees one only once Tim has ticked it
--   signup_opens          each time Tim opens the page for one owner: which agreement, for how long, and what was agreed to be shown
--   signup_offers         only where Tim offers an agreement's owners more than one fee: those fees, and which each owner has chosen ("Yes to all", 8:53am, 29 December)
--   appraisal_events      two more kinds: fee_asked (a seller asked for a fee discussion) and fee_offered (Tim offered one)
-- The page shows a home's ordinary agreement while it is still a draft. The fee is that agreement's own config, so it is kept in one place. While owners are
-- choosing between fees it has none, so it can't be agreed to or signed any other way; once they have all chosen the same one, that goes on it.
-- The database decides at every read and at the tap: signup_live() is the one check. It needs the seller's own sign-in, on the newest version, not taken
-- back, unlocked by Tim within the hour, and a code from their own email used AFTER he unlocked it (the sign-in time in their session, amr).

set local lock_timeout = '5s';

-- ═══════════════ 1. tables ═══════════════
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
-- read by Tim alone; written only by the functions below
create policy signup_settings_agent_read on public.signup_settings for select to authenticated using (public.is_agent());
create policy agreement_summaries_agent_read on public.agreement_summaries for select to authenticated using (public.is_agent());
create policy signup_opens_agent_read on public.signup_opens for select to authenticated using (public.is_agent());
create policy signup_offers_agent_read on public.signup_offers for select to authenticated using (public.is_agent());
revoke all on public.signup_settings, public.agreement_summaries, public.signup_opens, public.signup_offers from anon, authenticated;
grant select on public.signup_settings, public.agreement_summaries, public.signup_opens, public.signup_offers to authenticated;

alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed',
  'fee_asked', 'fee_offered'));

-- ═══════════════ 2. the fee's own figures (src/fee-core.js is the same rules in the page) ═══════════════
create function public.fee_num(v jsonb) returns numeric language sql immutable set search_path = public as $$
  select coalesce(substring(regexp_replace(coalesce(v #>> '{}', ''), '[^0-9.]', '', 'g') from '^([0-9]+\.?[0-9]*|\.[0-9]+)')::numeric, 0) $$;
-- what is still missing before the fee can be shown or agreed to; null when it is whole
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
-- only the fee's figures, blanks left out: two fees are the same when these are
create function public.fee_pick(f jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, btrim(f->>k)), '{}'::jsonb) from unnest(array['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min']) k
   where jsonb_typeof(f) = 'object' and btrim(coalesce(f->>k, '')) <> '' $$;

-- a config with this fee in place of whatever fee it had; an empty one takes the fee off
create function public.fee_put(f jsonb, p_fee jsonb) returns jsonb language sql immutable set search_path = public as $$
  select (f - array['flat', 'thr', 'aboveType', 'pct', 'aboveAmt', 'thr2', 'pct2', 'min']) || public.fee_pick(p_fee) $$;

-- Tim's usual figures. Only the fields below are kept, each a figure he typed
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

-- a summary of one part, for one agreement version. Any change to its words takes Tim's tick off, unless he ticks it in the same go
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

-- ═══════════════ 3. asking for a fee discussion ═══════════════
-- The three rules (12 and 28 December): everyone who's deciding will be there, Tim is the agent they'd choose, and they're ready to sign that day. The
-- database works out the answer from what was ticked. It never opens the page: only Tim can. p: { when: one of four, here: [the places, from 0, of those it was addressed to who can be there: vendor_signup_state gives their names in that order], other, everyone, choice, ready, sample }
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
  -- only people this copy was addressed to can be ticked; anyone else is in words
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

-- Tim offers one by hand: kept on the appraisal's history. It sends nothing and opens nothing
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

-- ═══════════════ 4. the fee, or the fees to choose from, and the lock ═══════════════
-- the one fee every named owner on it has chosen, or null until they all have
create function public.signup_chosen(p_agreement uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when bool_and(f.picks->(p.id::text)->'fee' is not null) and count(distinct f.picks->(p.id::text)->'fee') = 1 then (array_agg(f.picks->(p.id::text)->'fee'))[1] end
    from public.signup_offers f join public.agreement_people p on p.agreement_id = f.agreement_id and p.legal_name <> '' where f.agreement_id = p_agreement $$;
-- is this fee one of these, exactly
create function public.fee_offered(p_offers jsonb, f jsonb) returns boolean language sql immutable set search_path = public as $$ select exists (select 1 from jsonb_array_elements(p_offers) v where v = f) $$;
-- the fees still being chosen from, or null when there is just the one: once someone has agreed, or the agreement has gone out, the fee is fixed. A whole fee
-- that isn't one of those offered is Tim's own, typed there since: that is the fee
create function public.signup_choices(ag public.agreements) returns jsonb language sql stable security definer set search_path = public as $$
  select f.offers from public.signup_offers f where f.agreement_id = ag.id and ag.status = 'draft' and not exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null)
    and (public.fee_missing(ag.config) is not null or public.fee_offered(f.offers, public.fee_pick(ag.config))) $$;
-- a few were offered, nobody has agreed yet, and the fee there now is not whole, or is one of them that they haven't all chosen: nothing can be signed on it, or go
-- out to be. Once it has gone out the fee is fixed, for an owner added since too: they sign to it or they don't. What Tim is part way through typing stays where he typed it (his page saves box by box); the sellers' page never shows it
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
-- Tim is part way through a fee of his own: some figure of it is there. The shape alone, or the 250000 his page fills in by itself, is not one
create function public.fee_begun(f jsonb) returns boolean language sql immutable set search_path = public as $$
  select public.fee_missing(f) is not null and public.fee_pick(f) - array['aboveType', 'min'] - case when public.fee_num(f->'thr') = 250000 then 'thr' else '' end <> '{}' $$;
-- someone has chosen, or an owner was added, changed or taken off: the one they have now all chosen goes on the agreement, or one they haven't comes off. Never
-- over a fee Tim has begun typing, unless he says so himself (p_over)
create function public.signup_settle(p_agreement uuid, p_over boolean) returns void language plpgsql security definer set search_path = public as $$
declare f jsonb := public.signup_chosen(p_agreement);
begin
  update public.agreements a set config = public.fee_put(a.config, f) where a.id = p_agreement and public.signup_choices(a) is not null and (p_over or not public.fee_begun(a.config)) and a.config is distinct from public.fee_put(a.config, f);
end $$;
create function public.signup_people_moved() returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- a different name or email is a different person, whatever row they are in: the choice made before is not theirs. Kept once anyone has agreed
  if tg_op <> 'INSERT' and (tg_op = 'DELETE' or lower(btrim(old.email)) is distinct from lower(btrim(new.email)) or lower(btrim(old.legal_name)) is distinct from lower(btrim(new.legal_name)) or old.agreement_id <> new.agreement_id) then
    update public.signup_offers f set picks = f.picks - old.id::text where f.agreement_id = old.agreement_id and f.picks ? old.id::text and not exists (select 1 from public.agreement_people p where p.agreement_id = old.agreement_id and p.signed_at is not null);
  end if;
  if tg_op <> 'INSERT' and exists (select 1 from public.signup_offers where agreement_id = old.agreement_id) then perform public.signup_settle(old.agreement_id, false); end if;
  if tg_op <> 'DELETE' and exists (select 1 from public.signup_offers where agreement_id = new.agreement_id) then perform public.signup_settle(new.agreement_id, false); end if;
  return null;
end $$;
create trigger agreement_people_offers after insert or delete or update of legal_name, email, agreement_id on public.agreement_people for each row execute function public.signup_people_moved();
-- Tim puts a fee on the agreement, or offers a few: p_fee is a fee, or { offers: [two or more] }. p_seen: the agreement's updated_at as his page read it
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
-- chosen together, on Tim's device with the owners beside him. Nobody has agreed to anything by it: each still taps for themselves, on a code from their own email
create function public.agent_fee_together(p_agreement uuid, p_seen timestamptz, p_fee jsonb, p_sure boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare ag public.agreements; f jsonb := public.fee_pick(p_fee); who text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into ag from public.agreements where id = p_agreement for no key update;
  if ag.id is null or ag.status <> 'draft' or exists (select 1 from public.agreement_people where agreement_id = ag.id and signed_at is not null) then raise exception 'The fee on this agreement is fixed'; end if;
  if ag.updated_at is distinct from p_seen then raise exception 'The agreement was changed somewhere else while this was open. Open this page again to see it'; end if;
  if not public.fee_offered(coalesce(public.signup_choices(ag), '[]'::jsonb), f) then raise exception 'That fee isn''t one of those offered'; end if;
  -- someone who chose a different one on their own page is never overridden without Tim knowing (p_sure: he has been told, and tapped again)
  select string_agg(coalesce(nullif(btrim(p.pref_name), ''), split_part(btrim(p.legal_name), ' ', 1)), ' and ' order by p.position) into who from public.signup_offers o join public.agreement_people p on p.agreement_id = o.agreement_id and p.legal_name <> ''
   where o.agreement_id = ag.id and o.picks->(p.id::text)->>'how' = 'own' and o.picks->(p.id::text)->'fee' <> f;
  if who is not null and p_sure is not true then raise exception '% chose a different one on their own page. Tap again if that has changed', who; end if;
  -- an owner who had chosen this one for themselves keeps their own
  update public.signup_offers o set picks = (select coalesce(jsonb_object_agg(p.id, case when o.picks->(p.id::text)->'fee' = f then o.picks->(p.id::text) else jsonb_build_object('fee', f, 'at', now(), 'how', 'together') end), '{}'::jsonb)
    from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '') where o.agreement_id = ag.id;
  perform public.signup_settle(ag.id, true); perform public.log_event(ag.id, auth.jwt()->>'email', 'fee_chosen', jsonb_build_object('fee', f, 'how', 'together'));
  select * into ag from public.agreements where id = ag.id; return to_jsonb(ag);
end $$;
-- Tim opens the page for one owner. p_fee: the fee, or { offers }, as he sees it on his screen, so what he confirms is what is there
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

-- the emailed code for one open page: asked for by that owner, or by Tim with them beside him. It gives the notify function who to send it to, a few times at
-- most, and never the code: that is made by the sign-in service and goes in the email alone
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

-- when this session last proved it holds its own email: the newest emailed code or link in it. A refreshed session keeps the first time
create function public.signin_code_at() returns timestamptz language sql stable security definer set search_path = public as $$
  select max(to_timestamp((x->>'timestamp')::numeric)) from jsonb_array_elements(case when jsonb_typeof(auth.jwt()->'amr') = 'array' then auth.jwt()->'amr' else '[]'::jsonb end) x
   where jsonb_typeof(x) = 'object' and x->>'method' in ('otp', 'magiclink') and jsonb_typeof(x->'timestamp') = 'number' $$;
-- the open page for the seller signed in, or null. p_code: also ask for a code used since Tim opened it (the session's time is in whole seconds)
create function public.signup_live(p_snapshot uuid, p_code boolean) returns public.signup_opens language sql stable security definer set search_path = public as $$
  select o from public.signup_opens o join public.agreements ag on ag.id = o.agreement_id join public.agreement_people pr on pr.id = o.person_id and pr.agreement_id = ag.id
   where auth.uid() is not null and o.snapshot_id = p_snapshot and o.email = lower(coalesce(auth.jwt()->>'email', '')) and lower(btrim(pr.email)) = o.email
     and o.ended_at is null and o.ends_at > now() and o.snapshot_id = public.appraisal_vendor_newest(o.chain_id)
     and ag.status in ('draft', 'sent', 'parked') and ag.property_id = o.property_id
     and case when o.offers is null then public.fee_missing(ag.config) is null and public.fee_pick(ag.config) = o.fee else coalesce(o.offers = public.signup_choices(ag), public.fee_offered(o.offers, public.fee_pick(ag.config))) end     -- the fee, or fees, he confirmed, and nothing else
     and (not p_code or public.signin_code_at() >= date_trunc('second', o.opened_at))
   limit 1 $$;

-- this seller's own agreement, once they have tapped: the lock ends with the last tap, and a reply lost on the way must never leave them told they haven't agreed.
-- { agreement_id, remaining, cooling_off_until, already }, or null. Only their own email's own tap, and nothing of the agreement's words or fee
create function public.signup_agreed(p_snapshot uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('agreement_id', ag.id, 'remaining', (select count(*) from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is null and p.legal_name <> ''), 'cooling_off_until', ag.cooling_off_until, 'already', true)
    from public.signup_opens o join public.agreements ag on ag.id = o.agreement_id join public.agreement_people pr on pr.id = o.person_id and pr.agreement_id = ag.id
   where auth.uid() is not null and o.snapshot_id = p_snapshot and o.email = lower(coalesce(auth.jwt()->>'email', '')) and lower(btrim(pr.email)) = o.email and o.agreed_at is not null and pr.signed_at is not null
     and ag.status in ('draft', 'sent', 'parked', 'signed', 'countersigned')
   order by o.agreed_at desc limit 1 $$;

-- ═══════════════ 5. the page, and what the seller ticks on it ═══════════════
-- agreed: they have tapped already (a page open for a newer agreement than that one comes first).
-- { open, id, code, ends_at, names, agreed }: is there a page open for them, does it still want their code, and (a seller only) the names it was addressed to, for
-- "who can be there". Names alone, never another owner's email. Anyone else is told only that it is locked. mark, only while they are choosing between fees
-- on a page already open to them: changes when another owner has chosen, so the page is drawn again
create function public.vendor_signup_state(p_snapshot uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('open', o.id is not null, 'id', o.id, 'code', o.id is not null and (public.signup_live(p_snapshot, true)).id is null, 'ends_at', o.ends_at, 'agreed', case when o.id is null or o.agreement_id::text = public.signup_agreed(p_snapshot)->>'agreement_id' then public.signup_agreed(p_snapshot) end,
    'names', case when coalesce(public.appraisal_vendor_ok(p_snapshot), false) then (select jsonb_agg(btrim(coalesce(r->>'name', '')) order by i) from public.appraisal_snapshots s, jsonb_array_elements(s.recipients) with ordinality as x(r, i) where s.id = p_snapshot) end)
      || coalesce((select jsonb_build_object('mark', md5(a.config::text || f.picks::text || (select jsonb_agg(jsonb_build_array(p.id, p.legal_name) order by p.id) from public.agreement_people p where p.agreement_id = a.id)::text)) from public.signup_offers f join public.agreements a on a.id = f.agreement_id where f.agreement_id = (public.signup_live(p_snapshot, true)).agreement_id and o.offers is not null), '{}'::jsonb)
    from (select (public.signup_live(p_snapshot, false)).*) o $$;
-- the terms as they stand, in one short mark: the page gives back the mark it was shown, so nobody agrees to terms or summaries changed since. Not the ticks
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
  -- choosing between fees: fee is null until they have all chosen the same one. Of another owner, only whether they have chosen, and whether it is the same
  return jsonb_build_object('ends_at', o.ends_at, 'mode', o.mode, 'fee', case when o.offers is null then o.fee when not public.signup_unsettled(ag) then public.fee_pick(ag.config) end, 'seen', public.signup_seen(ag), 'person_id', o.person_id, 'agreed', exists (select 1 from public.agreement_people where id = o.person_id and signed_at is not null),
    'agreement', jsonb_build_object('id', ag.id, 'ref', ag.ref, 'address', ag.address, 'agreement_version', ag.agreement_version, 'config', case when public.signup_unsettled(ag) then public.fee_put(ag.config, '{}') else ag.config end - 'agent_notes', 'answers', ag.answers, 'legal', ag.legal),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'legal_name', p.legal_name, 'pref_name', p.pref_name, 'agreed', p.signed_at is not null) order by p.position), '[]'::jsonb) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> ''),
    'summaries', (select coalesce(jsonb_agg(jsonb_build_object('part', x.part, 'gist', x.gist, 'more', x.more) order by x.part), '[]'::jsonb) from public.agreement_summaries x where x.agreement_version = ag.agreement_version and x.checked_at is not null))
    || case when o.offers is null or public.signup_choices(ag) is null then '{}'::jsonb else (select jsonb_build_object('offers', o.offers, 'mine', f.picks->(o.person_id::text)->'fee',
         'others', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'chosen', f.picks ? p.id::text, 'same', coalesce(f.picks->(p.id::text)->'fee' = f.picks->(o.person_id::text)->'fee', false)) order by p.position), '[]'::jsonb) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '' and p.id <> o.person_id))
         from public.signup_offers f where f.agreement_id = ag.id) end;
end $$;
-- this owner chooses one of the fees offered. It agrees to nothing, and can be changed until someone has agreed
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
-- the same three things the agreement's own pages keep: the parts gone through, the ticks before signing, and the legal advice choice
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

-- ═══════════════ 6. tapping to agree ═══════════════
-- Beside vendor_sign, with the same checks. What is sealed is taken from the database, not from the page: the terms, the fee, the ticks and who tapped. The
-- page adds only what it showed (p_shown: the front page's words, the disclosures it draws, the button's words and the text of the summaries).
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
  -- both of the Real Estate Authority's guides, and which edition of each: without that, nothing shows what they were given
  for k in select unnest(array['agency', 'sale_purchase']) loop
    if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_shown->'rea_guides') = 'array' then p_shown->'rea_guides' else '[]'::jsonb end) g where g->>'guide' = k and btrim(coalesce(g->>'version', '')) <> '' and btrim(coalesce(g->>'file', '')) <> '') then
      raise exception 'The Real Estate Authority''s guides didn''t load. Please open the page again'; end if;
  end loop;
  -- after the first, the ticks are fixed, so each later owner says for themselves that it all happened
  if exists (select 1 from public.agreement_people where agreement_id = ag.id and signed_at is not null) and (p_shown->'confirmed') is distinct from 'true'::jsonb then raise exception 'Please tick that these happened for you too'; end if;
  if me.user_id is not null and me.user_id <> auth.uid() then raise exception 'Signer not found'; end if;
  snap := (p_shown - array['signing_method', 'id_check', 'config', 'answers', 'legal', 'people', 'signer', 'agreement_version', 'agreement_ref', 'tap']) || jsonb_build_object(
    'agreement_version', ag.agreement_version, 'agreement_ref', ag.ref, 'config', ag.config - 'agent_notes', 'answers', ag.answers, 'legal', ag.legal,
    'people', (select jsonb_agg(jsonb_build_object('legal_name', p.legal_name, 'email', p.email) order by p.position) from public.agreement_people p where p.agreement_id = ag.id),
    'signer', jsonb_build_object('name', me.legal_name, 'email', me.email), 'signing_method', 'Agreed by tapping',
    'tap', jsonb_build_object('button', left(p_shown->>'button', 200), 'tapped_at', tapped, 'code_sent_by', 'email', 'code_used_at', public.signin_code_at(), 'opened_at', o.opened_at,
      'where', case o.mode when 'in_person' then 'With Tim, on his device' else 'From their own link' end, 'fee', agreed_fee,
      'summaries', (select coalesce(jsonb_agg(jsonb_build_object('part', x.part, 'gist', x.gist, 'more', x.more) order by x.part), '[]'::jsonb) from public.agreement_summaries x where x.agreement_version = ag.agreement_version and x.checked_at is not null))
      -- the fees they chose from, and who chose it when. Tim's own in their place: nothing to say
      || coalesce((select jsonb_build_object('offered', f.offers, 'chosen', (select jsonb_agg(jsonb_build_object('name', p.legal_name, 'at', f.picks->(p.id::text)->'at', 'how', f.picks->(p.id::text)->'how') order by p.position) from public.agreement_people p where p.agreement_id = ag.id and p.legal_name <> '' and f.picks ? p.id::text))
           from public.signup_offers f where f.agreement_id = ag.id and public.fee_offered(f.offers, agreed_fee)), '{}'::jsonb));
  -- the agreement stays a draft until the last of them agrees: once it is 'sent', everyone on it can read it all, the fee too, from their own sign-in
  update public.signup_opens set agreed_at = tapped where id = o.id;   -- first: the signature below is refused without it
  insert into public.signatures (agreement_id, person_id, signer_role, signer_name, image_path, snapshot, snapshot_sha256, user_agent)
    values (ag.id, me.id, 'client', me.legal_name, null, snap, encode(digest(snap::text, 'sha256'), 'hex'), left(p_user_agent, 1000));
  update public.agreement_people set signed_at = tapped where id = me.id;
  perform public.log_event(ag.id, o.email, 'signed', jsonb_build_object('name', me.legal_name, 'method', 'tapped to agree'));
  select count(*) into remaining from public.agreement_people where agreement_id = ag.id and signed_at is null and legal_name <> '';
  -- tied to their sign-in only once the agreement is theirs to read, as claim_my_agreements does (which ties the others when they next sign in)
  if remaining = 0 or ag.status <> 'draft' then update public.agreement_people set user_id = auth.uid() where id = me.id and user_id is null; end if;
  if remaining = 0 then
    dl := public.cooling_off_deadline(tapped, coalesce((ag.config->>'approach') = 'unsolicited', false));
    update public.agreements set status = 'signed', sent_at = coalesce(sent_at, now()), signed_at = tapped, cooling_off_until = dl where id = ag.id;
    perform public.log_event(ag.id, 'system', 'all_signed', jsonb_build_object('cooling_off_until', dl));
    update public.signup_opens set ended_at = now(), ended_why = 'agreed' where agreement_id = ag.id and ended_at is null;
  end if;
  return jsonb_build_object('agreement_id', ag.id, 'remaining', remaining, 'cooling_off_until', dl);
end $$;

-- where a few fees were offered, nobody signs, by hand or by tapping, until it is settled, nor on a page showing another fee.
-- A signature may say it was tapped, with a code, only when this page did it: the ordinary way of signing takes its words from the seller's own page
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

-- ═══════════════ 7. the sealed copy: look 17 ═══════════════
-- The closing panel's standard words said the fee can wait. Page two now ends with a request for a fee discussion, so the standard blurb says how that
-- works (drawn for Tim, and "1 yes", 9:23pm). A panel still holding an earlier standard, word for word, takes it; Tim's own words are kept.
-- src/appraisal-core.js holds the same words (CLOSER), and draws the standard button as "Request a fee discussion": fee words are sealed nowhere but in
-- the blurb, so the rule on wording (appraisal_wording_problem) stays as it is. Copies already sent never change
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

-- ═══════════════ 8. the question about other agents, in clearer words (src/qa-core.js has the same) ═══════════════
-- a sent appraisal with no question list of its own is read from the standard set, so its words would change under its sellers: stop instead. The same for a
-- signed agreement with one set amount: its PDF's guide page would read differently (fn/pdf.ts guideFee). There were none of either on 29 December 2026
do $x$ begin
  if exists (select 1 from public.appraisal_views v where jsonb_typeof(v.setup->'priorities'->'qs') is distinct from 'array' and exists (select 1 from public.appraisal_snapshots s where s.appraisal_id = v.id)) then raise exception '119: a sent appraisal has no question list of its own'; end if;
  if exists (select 1 from public.agreements a where a.config->>'aboveType' = 'none' and (a.signed_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null))) then raise exception '119: an agreement is already signed with one set amount'; end if;
end $x$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.ap_pri_set(jsonb)'::regprocedure);
  if (length(d) - length(replace(d, 'Have you met with everyone you planned to?', ''))) <> length('Have you met with everyone you planned to?') or position('Still one or two to see' in d) = 0 then raise exception '119: ap_pri_set is not as expected'; end if;
  execute replace(replace(d, 'Have you met with everyone you planned to?', 'Have you spoken to all the agents you plan to?'), 'Still one or two to see', 'Still one or two to go');
end $x$;

-- ═══════════════ 9. who may call what ═══════════════
do $x$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('fee_num', 'fee_missing', 'fee_pick', 'fee_put', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'agent_fee_set', 'agent_fee_together', 'vendor_fee_choose', 'agent_signup_settings_save', 'agent_agreement_summary', 'vendor_fee_ask', 'agent_fee_offer',
      'agent_signup_open', 'agent_signup_close', 'signup_code_claim', 'signin_code_at', 'signup_live', 'signup_seen', 'signup_agreed', 'guard_tapped_signature', 'vendor_signup_state', 'vendor_signup_read', 'vendor_signup_tick', 'vendor_signup_agree', 'ap_blurb_17') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    if f::text ~ '^(public\.)?(agent_|vendor_|signup_code_claim)' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $x$;
