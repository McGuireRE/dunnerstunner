-- 058: removals and the Healthy Homes start (Tim, 4 December 2026, 1:19pm, four answers; 1:25pm "yes to the look").
--
-- What changes:
--   * Appraisals can be archived (any appraisal, sent or not) and deleted (never-sent drafts only). A deleted draft waits in Removed
--     for 30 days, where Tim can bring it back, and is then deleted for good with its comparables and photo records. A sent appraisal
--     is never touched: its row, its sealed copy and the vendor's link stay exactly as they are (guard_appraisal_view is unchanged, and
--     archiving writes nothing to the appraisal).
--   * A property file started by mistake can be removed while nothing on it is signed, sent or filed. It waits in Properties, under
--     Removed, for 30 days, where Tim can bring it back. A removed file is hidden from Tim's lists (one restrictive read policy) and
--     its address is released, so the same address can be started again as a new file; the address is kept on the shelf and goes back
--     when the file is brought back. Its never-sent appraisal drafts come off with it and come back with it. A removed property file is
--     never deleted by this migration: after 30 days it leaves the Removed list and stays locked away (parts of a file's history are
--     kept for good by design, so wiping one needs its own decision).
--   * Tim can start a Healthy Homes checklist himself on a property whose agreement is signed (his answer: "yes, optional. not every
--     property is a rental proposition"). It is the same record vendor_form_start makes; nothing reminds him until one exists.
--
-- Where a record sits is kept in one new table, record_shelf, beside the records (never on them), so a sent appraisal's row never
-- changes. Only the functions below write it; Tim reads it.
--
-- A removed file takes no new work and never takes its address back by itself (independent review, 4 December 2026): two small new
-- triggers. One keeps a removed file's address blank whatever writes to it (the triggers that copy a draft agreement's or a
-- pre-listing's address onto its property still run; their other changes land as before). The other refuses a new first visit,
-- disclosures check, appraisal, agreement or Questions before we meet on a removed file ("Bring it back first"), so nothing started
-- from an old link or a phone's saved list can land on a file Tim can't see.
--
-- Additive: one table, one read policy on properties, new functions, new triggers. No existing function, trigger or policy is changed
-- or replaced. Applying it moves nothing: record_shelf starts empty.

create table public.record_shelf (
  kind text not null check (kind in ('appraisal', 'property')),
  record_id uuid not null,
  state text not null check (state in ('archived', 'removed')),
  at timestamptz not null default now(),
  by text not null default '',
  label text not null default '' check (length(label) <= 400),
  kept jsonb not null default '{}'::jsonb check (jsonb_typeof(kept) = 'object'),
  primary key (kind, record_id),
  constraint record_shelf_property_removed_only check (kind <> 'property' or state = 'removed')
);
alter table public.record_shelf enable row level security;
create policy record_shelf_agent_read on public.record_shelf for select to authenticated using (public.is_agent());
revoke all on public.record_shelf from anon;
revoke insert, update, delete, truncate, trigger, references on public.record_shelf from authenticated;

-- is this property file in Removed? (used by the read policy below, so it must be callable by a signed-in user; it says nothing else)
create function public.property_is_removed(p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.record_shelf s where s.kind = 'property' and s.record_id = p_id and s.state = 'removed')
$$;
revoke all on function public.property_is_removed(uuid) from public, anon;
grant execute on function public.property_is_removed(uuid) to authenticated;

-- Tim's lists never show a removed file. Restrictive, so it only ever narrows what prop_agent allows; vendors' reads are untouched
-- (nothing a vendor can see is ever removable). The functions that own the records still see every row.
create policy prop_agent_not_removed on public.properties as restrictive for select to authenticated
  using (not public.is_agent() or not public.property_is_removed(id));

-- what an appraisal is called on the shelf: its address, else a title Tim gave it (not the standing "Market appraisal"), else "No address yet"
create function public.appraisal_shelf_label(p_address text, p_title text) returns text language sql immutable as $$
  select left(coalesce(nullif(btrim(p_address), ''), case when lower(btrim(coalesce(p_title, ''))) in ('', 'market appraisal') then null else btrim(p_title) end, 'No address yet'), 400)
$$;
revoke all on function public.appraisal_shelf_label(text, text) from public, anon, authenticated;

-- a removed file's address stays released: anything that writes an address onto it while it is in Removed leaves it blank
-- (agent_property_shelve takes the file off the shelf before it puts the address back)
create function public.guard_removed_property() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.address is distinct from old.address and btrim(coalesce(new.address, '')) <> '' and public.property_is_removed(old.id) then
    new.address := '';
  end if;
  return new;
end $$;
revoke all on function public.guard_removed_property() from public, anon, authenticated;
create trigger removed_property_address before update of address on public.properties for each row execute function public.guard_removed_property();

-- and it takes no new work
create function public.guard_removed_file() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.property_id is not null and public.property_is_removed(new.property_id) then
    raise exception 'This property file is in Removed. Bring it back first';
  end if;
  return new;
end $$;
revoke all on function public.guard_removed_file() from public, anon, authenticated;
create trigger removed_file_guard before insert on public.first_visits for each row execute function public.guard_removed_file();
create trigger removed_file_guard before insert on public.property_inspections for each row execute function public.guard_removed_file();
create trigger removed_file_guard before insert on public.appraisal_views for each row execute function public.guard_removed_file();
create trigger removed_file_guard before insert on public.agreements for each row execute function public.guard_removed_file();
create trigger removed_file_guard before insert on public.prelistings for each row execute function public.guard_removed_file();

-- why an appraisal can't be deleted ('' when it can): only a draft that was never sent and that nothing kept for good points at
create function public.appraisal_delete_block(p_id uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then return 'Appraisal not found'; end if;
  if r.status = 'sent' or exists (select 1 from public.appraisal_snapshots s where s.appraisal_id = p_id or s.chain_id = p_id) then
    return 'This appraisal has been sent, so it can''t be deleted. Archive it instead: their link and sealed copy stay as they are';
  end if;
  if exists (select 1 from public.appraisal_versions v where v.appraisal_id = p_id or v.previous_id = p_id or v.chain_id = p_id) then
    return 'This is an update of an appraisal already sent, so it can''t be deleted. Archive it instead';
  end if;
  if exists (select 1 from public.appraisal_events e where e.chain_id = p_id)
     or exists (select 1 from public.appraisal_priorities x where x.chain_id = p_id)
     or exists (select 1 from public.appraisal_vendor_plans x where x.chain_id = p_id)
     or exists (select 1 from public.appraisal_doc_opens x where x.chain_id = p_id) then
    return 'A vendor has answered or opened something on this appraisal, so it can''t be deleted. Archive it instead';
  end if;
  if exists (select 1 from public.prelistings l where l.appraisal_id = p_id) then
    return 'Questions before we meet were started from this appraisal, so it can''t be deleted. Archive it instead';
  end if;
  return '';
end $$;
revoke all on function public.appraisal_delete_block(uuid) from public, anon, authenticated;

-- archive, unarchive, remove (delete, with 30 days to bring it back) or restore (bring back) one appraisal
create function public.agent_appraisal_shelve(p_id uuid, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; s public.record_shelf; me text := coalesce(auth.jwt()->>'email', ''); why text; lbl text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_action is null or p_action not in ('archive', 'unarchive', 'remove', 'restore') then raise exception 'Unknown action'; end if;
  perform pg_advisory_xact_lock(hashtext('shelf:appraisal:' || coalesce(p_id::text, '')));
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  select * into s from public.record_shelf where kind = 'appraisal' and record_id = p_id;
  lbl := public.appraisal_shelf_label(r.address, r.title);
  if p_action = 'archive' then
    if s.state = 'removed' then raise exception 'This appraisal is in Removed. Bring it back first'; end if;
    if s.state is null then
      insert into public.record_shelf (kind, record_id, state, by, label) values ('appraisal', p_id, 'archived', me, lbl);
    end if;
  elsif p_action = 'unarchive' then
    if s.state = 'removed' then raise exception 'This appraisal is in Removed. Bring it back first'; end if;
    delete from public.record_shelf where kind = 'appraisal' and record_id = p_id and state = 'archived';
  elsif p_action = 'remove' then
    if s.state is distinct from 'removed' then
      why := public.appraisal_delete_block(p_id);
      if why <> '' then raise exception '%', why; end if;
      insert into public.record_shelf (kind, record_id, state, at, by, label, kept)
        values ('appraisal', p_id, 'removed', now(), me, lbl, jsonb_build_object('archived', coalesce(s.state = 'archived', false)))
        on conflict (kind, record_id) do update set state = 'removed', at = now(), by = excluded.by, label = excluded.label, kept = excluded.kept;
    end if;
  else
    if s.state is distinct from 'removed' then raise exception 'This appraisal isn''t in Removed'; end if;
    if s.kept ? 'with_property' and public.property_is_removed((s.kept->>'with_property')::uuid) then
      raise exception 'This came off with its property file. Bring the file back from Properties, under Removed';
    end if;
    if s.at < now() - interval '30 days' then raise exception 'It has been more than 30 days, so this can no longer be brought back'; end if;
    if coalesce((s.kept->>'archived')::boolean, false) then
      update public.record_shelf set state = 'archived', at = now(), by = me, kept = '{}'::jsonb where kind = 'appraisal' and record_id = p_id;
    else
      delete from public.record_shelf where kind = 'appraisal' and record_id = p_id;
    end if;
  end if;
  return jsonb_build_object('id', p_id, 'state', (select x.state from public.record_shelf x where x.kind = 'appraisal' and x.record_id = p_id));
end $$;
revoke all on function public.agent_appraisal_shelve(uuid, text) from public, anon;
grant execute on function public.agent_appraisal_shelve(uuid, text) to authenticated;

-- delete for good one appraisal that has waited in Removed for 30 days. The page asks first with p_dry (nothing is deleted: it only
-- learns whether the appraisal may still go), takes the photo and header files out of storage, then calls again to delete the record.
-- Checked again each time: a draft that something kept for good now points at is held (marked on the shelf), never deleted.
create function public.agent_appraisal_purge(p_id uuid, p_dry boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.record_shelf; why text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('shelf:appraisal:' || coalesce(p_id::text, '')));
  select * into s from public.record_shelf where kind = 'appraisal' and record_id = p_id;
  if not found or s.state <> 'removed' then raise exception 'This appraisal isn''t in Removed'; end if;
  if s.at > now() - interval '30 days' then raise exception 'A removed appraisal is kept for 30 days first'; end if;
  if s.kept ? 'held' then return jsonb_build_object('purged', false, 'ready', false, 'why', s.kept->>'held'); end if;
  if exists (select 1 from public.appraisal_views where id = p_id) then
    why := public.appraisal_delete_block(p_id);
    if why <> '' then
      update public.record_shelf set kept = kept || jsonb_build_object('held', why) where kind = 'appraisal' and record_id = p_id;
      return jsonb_build_object('purged', false, 'ready', false, 'why', why);
    end if;
    if coalesce(p_dry, false) then return jsonb_build_object('purged', false, 'ready', true); end if;
    delete from public.appraisal_views where id = p_id;
  elsif coalesce(p_dry, false) then
    return jsonb_build_object('purged', false, 'ready', true);
  end if;
  delete from public.record_shelf where kind = 'appraisal' and record_id = p_id;
  return jsonb_build_object('purged', true, 'ready', false);
end $$;
revoke all on function public.agent_appraisal_purge(uuid, boolean) from public, anon;
grant execute on function public.agent_appraisal_purge(uuid, boolean) to authenticated;

-- why a property file can't be removed ('' when it can): nothing on it may be signed, sent or filed
create function public.property_remove_block(p_id uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare p public.properties;
begin
  select * into p from public.properties where id = p_id;
  if not found then return 'Property not found'; end if;
  if p.stage in ('signed', 'live', 'under_offer', 'sold', 'settled', 'withdrawn') then
    return 'This file has been through signing, so it is kept';
  end if;
  if exists (select 1 from public.agreements a where a.property_id = p_id
        and (a.status <> 'draft' or a.sent_at is not null or a.signed_at is not null or a.countersigned_at is not null
          or exists (select 1 from public.agreement_people ap where ap.agreement_id = a.id and (ap.signed_at is not null or ap.id_verified_at is not null or ap.user_id is not null))
          or exists (select 1 from public.signatures g where g.agreement_id = a.id)
          or exists (select 1 from public.aml_files f where f.agreement_id = a.id)
          or exists (select 1 from public.lawyer_links l where l.agreement_id = a.id)
          or exists (select 1 from public.email_log e where e.agreement_id = a.id))) then
    return 'An agreement on this file has been sent, signed or had an ID check, so the file is kept';
  end if;
  if exists (select 1 from public.prelistings l where l.property_id = p_id
        and (l.status <> 'appraisal' or l.invited_at is not null or l.proceeded_at is not null or l.submitted_at is not null or l.user_id is not null)) then
    return 'Questions before we meet have been sent for this file, so it is kept';
  end if;
  if exists (select 1 from public.property_people pp where pp.property_id = p_id and pp.user_id is not null) then
    return 'A client''s sign-in is linked to this file, so it is kept';
  end if;
  if exists (select 1 from public.appraisal_snapshots s where s.property_id = p_id)
     or exists (select 1 from public.appraisal_views v where v.property_id = p_id and v.status = 'sent') then
    return 'An appraisal has been sent for this file, so it is kept';
  end if;
  if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists (select 1 from public.offer_requests x where x.property_id = p_id)
     or exists (select 1 from public.offer_links x where x.property_id = p_id) or exists (select 1 from public.offer_drafts x where x.property_id = p_id)
     or exists (select 1 from public.offer_blanks x where x.property_id = p_id) or exists (select 1 from public.offer_documents x where x.property_id = p_id)
     or exists (select 1 from public.offer_signings x where x.property_id = p_id) or exists (select 1 from public.offer_agreements x where x.property_id = p_id)
     or exists (select 1 from public.offer_rounds x where x.property_id = p_id) or exists (select 1 from public.offer_holds x where x.property_id = p_id)
     or exists (select 1 from public.offer_confirm_holds x where x.property_id = p_id) or exists (select 1 from public.offer_events x where x.property_id = p_id)
     or exists (select 1 from public.offer_mail_drafts x where x.property_id = p_id) or exists (select 1 from public.offer_mail_log x where x.property_id = p_id)
     or exists (select 1 from public.offer_deposit_holders x where x.property_id = p_id) then
    return 'This file has an offer, or its offer form has been set up, so it is kept';
  end if;
  if exists (select 1 from public.property_forms f where f.property_id = p_id) then
    return 'A document after signing is on this file, so it is kept';
  end if;
  if exists (select 1 from public.property_documents d where d.property_id = p_id and (coalesce(d.folder, '') <> 'photos' or d.shared_at is not null)) then
    return 'A document is filed on this file, so it is kept';
  end if;
  if exists (select 1 from public.property_inspections i where i.property_id = p_id and i.sent_at is not null) then
    return 'A disclosures check on this file went to the vendors, so it is kept';
  end if;
  if exists (select 1 from public.property_events e where e.property_id = p_id and e.kind <> 'filed_as_different') then
    return 'This file has a recorded history, so it is kept';
  end if;
  if exists (select 1 from public.ql_listings q where q.property_id = p_id) or exists (select 1 from public.campaign_stats c where c.property_id = p_id)
     or exists (select 1 from public.buyer_feedback b where b.property_id = p_id) then
    return 'Marketing has started for this file, so it is kept';
  end if;
  return '';
end $$;
revoke all on function public.property_remove_block(uuid) from public, anon, authenticated;

-- for the property file's page: can this file be removed, and if not, why
create function public.agent_property_removable(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare why text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if public.property_is_removed(p_id) then return jsonb_build_object('ok', false, 'removed', true, 'why', 'This file is in Removed'); end if;
  why := public.property_remove_block(p_id);
  return jsonb_build_object('ok', why = '', 'removed', false, 'why', why);
end $$;
revoke all on function public.agent_property_removable(uuid) from public, anon;
grant execute on function public.agent_property_removable(uuid) to authenticated;

-- remove a property file started by mistake, or bring it back within 30 days
create function public.agent_property_shelve(p_id uuid, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.properties; s public.record_shelf; me text := coalesce(auth.jwt()->>'email', ''); why text; addr text; other text; n integer := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_action is null or p_action not in ('remove', 'restore') then raise exception 'Unknown action'; end if;
  perform pg_advisory_xact_lock(hashtext('shelf:property:' || coalesce(p_id::text, '')));
  select * into p from public.properties where id = p_id for update;
  if not found then raise exception 'Property not found'; end if;
  select * into s from public.record_shelf where kind = 'property' and record_id = p_id;
  if p_action = 'remove' then
    if s.state = 'removed' then return jsonb_build_object('id', p_id, 'state', 'removed', 'appraisals', 0); end if;
    why := public.property_remove_block(p_id);
    if why <> '' then raise exception '%', why; end if;
    -- its appraisal drafts come off with it (none is sent, or the file would be kept); one already in Removed keeps its own clock
    with moved as (
      insert into public.record_shelf (kind, record_id, state, at, by, label, kept)
      select 'appraisal', v.id, 'removed', now(), me, public.appraisal_shelf_label(v.address, v.title),
             jsonb_build_object('with_property', p_id, 'archived', coalesce(x.state = 'archived', false))
        from public.appraisal_views v left join public.record_shelf x on x.kind = 'appraisal' and x.record_id = v.id
       where v.property_id = p_id and x.state is distinct from 'removed'
      on conflict (kind, record_id) do update set state = 'removed', at = now(), by = excluded.by, label = excluded.label, kept = excluded.kept
      returning record_id)
    select count(*) into n from moved;
    insert into public.record_shelf (kind, record_id, state, by, label, kept)
      values ('property', p_id, 'removed', me, left(coalesce(nullif(btrim(p.address), ''), 'No address yet'), 400), jsonb_build_object('address', p.address));
    -- the address is released, so the same address can be started again as a new file; it is kept above and goes back on restore
    update public.properties set address = '' where id = p_id;
    return jsonb_build_object('id', p_id, 'state', 'removed', 'appraisals', n);
  end if;
  if s.state is distinct from 'removed' then raise exception 'This file isn''t in Removed'; end if;
  if s.at < now() - interval '30 days' then raise exception 'It has been more than 30 days, so this file can no longer be brought back here'; end if;
  addr := coalesce(s.kept->>'address', '');
  -- the same address written exactly, or as agent_appraisal_create would match it ("Rd" for "Road")
  select o.address into other from public.properties o where o.id <> p_id and btrim(o.address) <> ''
     and (lower(trim(regexp_replace(o.address, '\s+', ' ', 'g'))) = lower(trim(regexp_replace(addr, '\s+', ' ', 'g'))) or public.appraisal_addr_same(o.address, addr))
   order by o.created_at limit 1;
  if length(btrim(addr)) >= 3 and other is not null then
    raise exception 'Another property file now has this address (%). Use that file, or remove it first', btrim(other);
  end if;
  delete from public.record_shelf where kind = 'property' and record_id = p_id;   -- off the shelf first, so its address can go back
  update public.properties set address = addr where id = p_id;
  -- the appraisal drafts that came off with it come back, as they were (an archived one to Archived)
  update public.record_shelf set state = 'archived', at = now(), by = me, kept = '{}'::jsonb
   where kind = 'appraisal' and state = 'removed' and kept->>'with_property' = p_id::text and coalesce((kept->>'archived')::boolean, false);
  with back as (delete from public.record_shelf where kind = 'appraisal' and state = 'removed' and kept->>'with_property' = p_id::text returning record_id)
  select count(*) into n from back;
  return jsonb_build_object('id', p_id, 'state', null, 'appraisals', n);
end $$;
revoke all on function public.agent_property_shelve(uuid, text) from public, anon;
grant execute on function public.agent_property_shelve(uuid, text) to authenticated;

-- Tim starts a Healthy Homes checklist himself, on the property's agreement in force (its newest that isn't ended or cancelled, which
-- must be signed: with a newer draft under way there is nothing to start it on, as on the page). It is the record vendor_form_start
-- makes when a vendor asks for one. Only this checklist: the Vendor Declaration stays the vendors' own to start.
create function public.agent_form_start(p_property uuid, p_kind text) returns uuid
language plpgsql security definer set search_path = public as $$
declare ag public.agreements; fid uuid; me text := coalesce(auth.jwt()->>'email', 'agent');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind is distinct from 'healthy_homes' then raise exception 'Only the Healthy Homes checklist is started here'; end if;
  if public.property_is_removed(p_property) then raise exception 'This file is in Removed'; end if;
  select * into ag from public.agreements where property_id = p_property and status not in ('ended', 'cancelled') order by created_at desc limit 1;
  if not found or ag.status not in ('signed', 'countersigned') then raise exception 'This comes after the agreement is signed'; end if;
  select id into fid from public.property_forms where agreement_id = ag.id and kind = p_kind;
  if fid is not null then return fid; end if;
  insert into public.property_forms (property_id, agreement_id, kind, form_version, created_by)
    values (ag.property_id, ag.id, p_kind, public.form_version(p_kind), me)
    on conflict (agreement_id, kind) do nothing returning id into fid;
  if fid is null then
    select id into fid from public.property_forms where agreement_id = ag.id and kind = p_kind;
    return fid;
  end if;
  perform public.log_event(ag.id, me, 'form_started', jsonb_build_object('form', p_kind, 'by', 'agent'));
  return fid;
end $$;
revoke all on function public.agent_form_start(uuid, text) from public, anon;
grant execute on function public.agent_form_start(uuid, text) to authenticated;
