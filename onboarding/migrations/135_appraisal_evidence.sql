-- 135: the written appraisal goes into the agency agreement as evidence (Tim, 1 January 2027: "if this appraisal turns into an AA. add the hyperlink",
-- "it gets inserted into the signed AA. it is evidence", "only ever locked if an appraisal with it in is signed").
-- Since 037 an agreement can hold the permanent link of a sent appraisal (config.apprUrl, clause 23.1), put there by a tap, on a draft only. Now:
--   1. it goes in by itself when Tim opens a draft agreement for a home he has sent an appraisal for, once its email has gone. When the newest one hasn't reached them, or
--      was withdrawn or put away, nothing goes in by itself: an older one in its place is for him to choose;
--   2. beside it is the day that version was sent (config.apprOn, a New Zealand day, always worked out here), so the signed agreement says which one and when;
--   3. until someone signs, a newer version moves the link on to it once its email has gone, on an agreement already out to be signed too. Whoever has it open is asked to
--      read it again before signing (126, and 119's own check);
--   4. the first signature fixes it for good, as it fixes the rest of the terms (guard_signed_agreement, not changed here).
-- An agreement someone has signed is never touched: it keeps the link it has, or none. Who can open an appraisal doesn't change.
-- Goes live BEFORE the page. Undo: 135_appraisal_evidence_undo.sql.

set local lock_timeout = '5s';   -- never queue behind a long piece of work, with signers queuing behind this

-- the permanent link of one sent version, and the day it was sent
create or replace function public.appraisal_link_of(p_chain uuid, p_version int) returns text language sql immutable set search_path = public as $$
  select 'https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' || p_chain::text || '&v=' || p_version::text $$;
create or replace function public.appraisal_link_on(p_link text) returns text language sql stable security definer set search_path = public as $$
  select to_char(s.sent_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD') from public.appraisal_snapshots s
   where coalesce(p_link, '') ~ '^https://packages\.dunnerstunner\.co\.nz/onboarding/\?appraisal=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}&v=[1-9][0-9]{0,3}$'
     and s.chain_id = (substring(p_link from 'appraisal=([0-9a-f-]{36})'))::uuid and s.version = (substring(p_link from '&v=([0-9]+)$'))::int $$;

-- 037's guard, with two things more: the day beside the link, and a link that may move on to a newer version of the same appraisal until someone signs
create or replace function public.guard_agreement_appr_link() returns trigger
language plpgsql security definer set search_path = public as $$
declare nv jsonb := coalesce(new.config, '{}'::jsonb)->'apprUrl'; ov jsonb := case when tg_op = 'UPDATE' then coalesce(old.config, '{}'::jsonb)->'apprUrl' end;
  signed boolean := tg_op = 'UPDATE' and exists (select 1 from public.agreement_people where agreement_id = new.id and signed_at is not null); dy text; moves boolean := false;
begin
  if jsonb_typeof(nv) is distinct from 'string' or not public.appraisal_link_like(nv #>> '{}') then   -- free text, as today: no day of ours beside it
    if not signed and coalesce(new.config->>'apprOn', '') <> '' then new.config := new.config - 'apprOn'; end if;
    return new;
  end if;
  if nv is not distinct from ov then
    -- the same link: rechecked only when the agreement's property moves (it must still be a version sent for the new property)
    if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id and not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
      raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
    end if;
  else
    -- 135: out to be signed, and nobody has: on to a newer version of the same appraisal, and nowhere else
    moves := tg_op = 'UPDATE' and not signed and old.status in ('sent', 'parked') and new.status = old.status and public.appraisal_link_on(ov #>> '{}') is not null
      and split_part(ov #>> '{}', '&v=', 1) = split_part(nv #>> '{}', '&v=', 1) and public.appraisal_link_on(nv #>> '{}') is not null and split_part(nv #>> '{}', '&v=', 2)::int > split_part(ov #>> '{}', '&v=', 2)::int;
    if tg_op = 'UPDATE' and not moves and (old.status <> 'draft' or new.status <> 'draft' or signed) then
      raise exception 'An appraisal link can only be added on a draft agreement that hasn''t been sent or signed';
    end if;
    if tg_op = 'INSERT' and new.status <> 'draft' then raise exception 'An appraisal link can only be added on a draft agreement'; end if;
    if not public.agreement_appr_link_ok(nv #>> '{}', new.property_id) then
      raise exception 'That isn''t the permanent link of an appraisal sent for this property. Use "Use the latest sealed appraisal", or type a different address';
    end if;
  end if;
  -- the day it was sent is never typed: worked out here each time, until someone signs
  if not signed then dy := public.appraisal_link_on(nv #>> '{}');
    if new.config->>'apprOn' is distinct from dy then new.config := case when dy is null then new.config - 'apprOn' else new.config || jsonb_build_object('apprOn', dy) end; end if; end if;
  return new;
end $$;

-- has the email with this copy gone: an agreement says they were given it, so until then it isn't put in by itself
create or replace function public.appraisal_reached(p_snapshot uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.appraisal_mail m where m.snapshot_id = p_snapshot and m.status = 'sent') $$;

-- the appraisal a new agreement for this home goes with: the newest one sealed for these owners, once its email has gone. When that one hasn't reached them, or has been
-- withdrawn or put away, there is none: an older one is left for Tim to choose
create or replace function public.agreement_appraisal_for(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select case when public.is_agent() then (
    select case when public.appraisal_reached(x.id) and not public.appraisal_withdrawn(x.id) and not exists (select 1 from public.record_shelf h where h.kind = 'appraisal' and h.record_id = x.appraisal_id)
        then jsonb_build_object('link', public.appraisal_link_of(x.chain_id, x.version), 'on', to_char(x.sent_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'), 'version', x.version) end
      from (select s.* from public.appraisal_snapshots s where s.property_id = p_property and s.sealed_at is not null and public.timeline_in_cycle(p_property, s.sent_at) order by s.sent_at desc, s.version desc limit 1) x) end $$;

-- put on a draft when Tim opens it, before the page reads it. The agreement as it is then, or null when there was nothing to do. Never over an address he typed,
-- never when he has said the appraisal was given another way or is still to come, and never once anyone has signed. One that is out to be signed never gains a link, but one
-- of ours on it moves on to the version they have, if that was missed when its email went (appraisal_link_follows, below)
create or replace function public.agent_agreement_appraisal(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare g public.agreements; u text; x jsonb; s public.appraisal_snapshots;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into g from public.agreements where id = p_id for no key update;
  if g.id is null or g.status not in ('draft', 'sent', 'parked') or exists (select 1 from public.agreement_people where agreement_id = g.id and signed_at is not null) or g.status = 'draft' and exists (select 1 from public.lawyer_links where agreement_id = g.id)
     or coalesce(g.config->>'appr', 'done') = 'pending' or coalesce(g.config->>'apprHow', '') <> '' or g.property_id is null or not public.timeline_in_cycle(g.property_id, g.created_at) then return null; end if;   -- (one from an earlier sale of the home is never touched)
  u := btrim(coalesce(g.config->>'apprUrl', ''));
  if u = '' then if g.status <> 'draft' then return null; end if; x := public.agreement_appraisal_for(g.property_id);   -- one that is out to be signed never gains a link by itself
  elsif public.appraisal_link_on(u) is not null then   -- ours already: the newest version of that same appraisal, and its day if it has none
    select * into s from public.appraisal_snapshots v where v.chain_id = (substring(u from 'appraisal=([0-9a-f-]{36})'))::uuid and v.property_id = g.property_id and not public.appraisal_withdrawn(v.id) and (public.appraisal_reached(v.id) or public.appraisal_link_of(v.chain_id, v.version) = u) order by v.version desc limit 1;
    if s.id is not null then x := jsonb_build_object('link', public.appraisal_link_of(s.chain_id, s.version), 'on', public.appraisal_link_on(public.appraisal_link_of(s.chain_id, s.version)), 'version', s.version); end if;
  end if;
  if x is null or (x->>'link' = u and (g.status <> 'draft' or g.config->>'apprOn' is not distinct from x->>'on')) then return null; end if;
  update public.agreements set config = coalesce(config, '{}'::jsonb) || jsonb_build_object('appr', 'done', 'apprUrl', x->'link', 'apprOn', x->'on') where id = g.id returning * into g;
  perform public.log_event(g.id, coalesce(auth.jwt()->>'email', 'agent'), 'appraisal_link', jsonb_build_object('now', 'version ' || (x->>'version')));
  return to_jsonb(g);
end $$;

-- every change to an agreement copies its address, title, owners and answers on to the home's file (agreement_after). The link going in by itself is not such a change: opening an
-- old draft would put back what the file has since had put right. Only the lines named here are added to that function
do $x$ declare d text := pg_get_functiondef('public.agreement_after()'::regprocedure); a text := $a$if new.property_id is null then return new; end if;
$a$; b text := $b$if new.property_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.config is distinct from old.config and (new.config - '{appr,apprUrl,apprOn}'::text[]) is not distinct from (old.config - '{appr,apprUrl,apprOn}'::text[])
     and row(new.property_id, new.status, new.address, new.answers) is not distinct from row(old.property_id, old.status, old.address, old.answers) then return new; end if;   -- only the appraisal's link moved (135): nothing else was said on the agreement, so the home's file keeps what it has
$b$; begin
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> 'f6b153715727784e5d52e2445693536c' then raise exception 'agreement_after has changed since 135 was written. Bring its new lines in first'; end if;
  execute replace(d, a, b);
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> '9fc919656afb9193d2b1cd5b4430e9e0' then raise exception '135: agreement_after did not come out as written'; end if;
end $x$;

-- a newer version reaches them (its email has gone): every agreement for that home that names an earlier version of it, and that nobody has signed, names this one.
-- Agreements are held one at a time in the order of their ids; someone signing at this moment is waited for, and then counts. Whatever happens here, the email stays
-- recorded as sent, so it can never go twice: the agreement catches up when he opens it. The wait for someone else's hold on it is kept under the database's own cut-off for
-- the whole statement (8 seconds for the sign-in roles), which nothing here could catch
create or replace function public.appraisal_link_follows() returns trigger language plpgsql security definer set search_path = public set lock_timeout = '3s' as $$
declare a record; s public.appraisal_snapshots; l text;
begin
  select * into s from public.appraisal_snapshots where id = new.snapshot_id; l := public.appraisal_link_of(s.chain_id, s.version);
  if s.property_id is null or public.appraisal_withdrawn(s.id) then return null; end if;
  for a in select g.id, g.config->>'apprUrl' as was from public.agreements g where g.property_id = s.property_id and g.status in ('draft', 'sent', 'parked') and coalesce(g.config->>'appr', '') <> 'pending' and public.timeline_in_cycle(g.property_id, g.created_at)
      and split_part(g.config->>'apprUrl', '&v=', 1) = split_part(l, '&v=', 1) and public.appraisal_link_on(g.config->>'apprUrl') is not null order by g.id for no key update loop
    if split_part(a.was, '&v=', 2)::int >= s.version or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null) then continue; end if;
    update public.agreements set config = config || jsonb_build_object('apprUrl', l) where id = a.id;
    perform public.log_event(a.id, coalesce(auth.jwt()->>'email', 'agent'), 'appraisal_link', jsonb_build_object('now', 'version ' || s.version, 'was', 'before that, version ' || split_part(a.was, '&v=', 2)));
  end loop;
  return null;
exception when others then raise warning '135: the link did not move on: %', sqlerrm; return null;
end $$;
create trigger appraisal_mail_follow after update of status on public.appraisal_mail for each row when (new.status = 'sent' and old.status is distinct from 'sent') execute function public.appraisal_link_follows();

revoke all on function public.appraisal_link_of(uuid, int), public.appraisal_link_on(text), public.appraisal_reached(uuid), public.agreement_appraisal_for(uuid), public.agent_agreement_appraisal(uuid), public.appraisal_link_follows() from public, anon, authenticated;
grant execute on function public.agreement_appraisal_for(uuid), public.agent_agreement_appraisal(uuid) to authenticated;
