-- 123: Doc signer, part B1 (Tim, 30 December 2026: "the tab should just be called doc signer ... the portal does both. remove the requirement for a solicitors ok").
-- A sale and purchase agreement for any address, listed with Tim or not, on the offers engine as it is: the same drafts, signing, rounds, seal and lock.
-- The build note is onboarding/QUICK-LISTING-PLAN.md, part B. NOT applied. Tests: tests/doc-signer-rollback.js and tests/doc-signer-race.js.
-- Undo: 123_doc_signer_undo.sql. Needs nothing from 121 or 122.
--
-- Two new columns, both empty on every row there is, and no new table:
--   property_offers.doc    null: an ordinary offer, exactly as before. {v: 1, kind: 'sale' | 'any', ...}: made in Doc signer. What belongs to that agreement only:
--                          the sellers' lawyer, who holds the deposit, and the legal description and title it uses. 'any' is part B2's; nothing here makes one.
--   properties.doc_draft   the same words while he gets one ready and there is no offer yet. It moves to the offer's own doc the moment the offer is added.
-- New: agent_doc_home, agent_doc_read, agent_doc_save, agent_doc_offer, agent_doc_drop (Tim's only); doc_listed, doc_row, doc_print, doc_facts_now (inside only).
-- New triggers, each only ever stricter: a draft of one of these can't be approved, or sent to sign, once the home or the sellers differ from what it was made with.
-- Replaced, checked first: guard_offer (doc is put on once, by agent_doc_offer, and its kind never changes), is_property_party (someone put down as the owner of a home that
--   isn't a property file can't open it by signing in: only takes access away), timeline_signs (an agreement made here for a home not listed with him isn't a listing's first offer).
set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.guard_offer()'::regprocedure)) <> 'e7712193d88c156648eb376c65f671be' then raise exception 'guard_offer has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.is_property_party(uuid)'::regprocedure)) <> '62dbf513444b28f5c14bc17d0564f948' then raise exception 'is_property_party has changed since 123 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.timeline_signs(uuid)'::regprocedure)) <> '714cd63c557dc5d0513b7763b294eb46' then raise exception 'timeline_signs has changed since 123 was written. Bring its new lines in first'; end if;
  -- these do the work, so their rules stay in one place
  if md5((select prosrc from pg_proc where oid = 'public.agent_offer_add(uuid,jsonb)'::regprocedure)) <> '9137e2cd3c51239c2872eed6ee81e67b' then raise exception 'agent_offer_add has changed since 123 was written. Read it again first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.lead_property_for(text)'::regprocedure)) <> 'b94eeedce8fe0c0cfee38d52504d5b27' then raise exception 'lead_property_for has changed since 123 was written. Read it again first'; end if;
end $x$;

-- ── 1. The marker ──────────────────────────────────────────────────────────────
alter table public.property_offers add column doc jsonb check (doc is null or (jsonb_typeof(doc) = 'object' and doc->>'v' = '1' and doc->>'kind' in ('sale', 'any') and length(doc::text) <= 20000) is true);
comment on column public.property_offers.doc is 'Null: an ordinary offer. Else made in Doc signer (123): {v, kind, ...}. Its kind never changes.';
alter table public.properties add column doc_draft jsonb check (doc_draft is null or (jsonb_typeof(doc_draft) = 'object' and doc_draft->>'v' = '1' and doc_draft->>'kind' = 'sale' and length(doc_draft::text) <= 20000) is true);
comment on column public.properties.doc_draft is 'Doc signer (123): an agreement being got ready for this home, before its offer is filled in.';

do $x$ declare d text; a text := E'  if tg_op = ''INSERT'' then\n'; b text := E'  if new.submission is distinct from old.submission and old.submission is not null then'; begin
  d := pg_get_functiondef('public.guard_offer()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) or length(d) - length(replace(d, b, '')) <> length(b) then raise exception '123: guard_offer isn''t as expected'; end if;
  d := replace(d, a, a || E'    if new.doc is not null then raise exception ''An agreement is started in Doc signer''; end if;   -- 123\n');
  d := replace(d, b, E'  -- 123: the mark that it was made in Doc signer is put on once, as it is made, and what kind of document it is never changes\n'
    || E'  if new.doc is distinct from old.doc and not (fn and new.doc is not null and case when old.doc is null then coalesce(current_setting(''offers.doc_new'', true), '''') = old.id::text and old.source = ''agent'' else new.doc->>''kind'' = old.doc->>''kind'' end) then raise exception ''That cannot be changed''; end if;\n' || b);
  execute d;
end $x$;

-- ── 2. A home that isn't a property file is Tim's alone ────────────────────────
create or replace function public.is_property_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  -- 123: a home that is only on record (a lead's, or one made in Doc signer) isn't opened by an owner's sign-in. It is once work starts on it as a property file
  select auth.uid() is not null and not exists (select 1 from public.properties h where h.id = pid and h.profile_only) and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role <> 'former' and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email','')))))
    or exists (select 1 from public.agreements a where a.property_id = pid and a.status not in ('ended','cancelled') and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = pid and pl.status <> 'closed'
               and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
               and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email','')))));
$$;

-- ── 3. Inside only ─────────────────────────────────────────────────────────────
-- listed with Tim: an agency agreement countersigned, in this round of owners
create function public.doc_listed(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.agreements a join public.properties p on p.id = a.property_id where a.property_id = p_property and a.status = 'countersigned' and a.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz))
$$;
do $x$ declare d text; a text := 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and'; begin
  d := pg_get_functiondef('public.timeline_signs(uuid)'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception '123: timeline_signs isn''t as expected'; end if;
  execute replace(d, a, 'where o.property_id = p_property and not coalesce(o.suspected_spam, false) and (o.doc is null or (o.doc->>''kind'' = ''sale'' and public.doc_listed(p_property))) and');
end $x$;
-- the boxes of Home and sellers, as they stand. p_offer null: the one being got ready
create function public.doc_facts_now(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('address', h.address, 'legal', coalesce(d.doc->>'legal', h.legal_description, ''), 'title', coalesce(d.doc->>'title', h.title_ref, ''), 'lawyer', coalesce(d.doc->'lawyer', '{}'::jsonb), 'holder', coalesce(d.doc->>'holder', ''),
    'sellers', (select coalesce(jsonb_agg(jsonb_build_object('id', pp.id, 'name', pp.legal_name, 'email', pp.email) order by pp.position, pp.legal_name, pp.id), '[]'::jsonb) from public.property_people pp where pp.property_id = h.id and coalesce(pp.role, 'owner') = 'owner'))
  from public.properties h cross join lateral (select coalesce(case when p_offer is null then h.doc_draft else (select o.doc from public.property_offers o where o.id = p_offer and o.property_id = h.id) end, '{}'::jsonb) doc) d
  where h.id = p_property
$$;
-- a print of what goes on the paper from that page: a draft carries the print it was made with
create function public.doc_print(p_property uuid, p_offer uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(jsonb_build_array(f->'address', f->'legal', f->'title', f->'lawyer', f->'holder', (select coalesce(jsonb_agg(btrim(s->>'name') order by n), '[]'::jsonb) from jsonb_array_elements(f->'sellers') with ordinality t(s, n)))::text)
  from (select public.doc_facts_now(p_property, p_offer) f) q
$$;
create function public.doc_row(p_property uuid, p_offer uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('property_id', h.id, 'offer_id', p_offer, 'profile_only', h.profile_only, 'listed', public.doc_listed(h.id),
    -- the address can be put right here only where nothing else hangs on it
    'readdress', h.profile_only and not exists (select 1 from public.leads l where l.property_id = h.id),
    'sent', p_offer is not null and exists (select 1 from public.offer_signings s where s.offer_id = p_offer and s.status not in ('cancelled', 'withdrawn')),
    'agreed', p_offer is not null and exists (select 1 from public.offer_agreements a where a.offer_id = p_offer),
    'now', public.doc_facts_now(h.id, p_offer), 'print', public.doc_print(h.id, p_offer))
  from public.properties h where h.id = p_property
$$;
-- a draft goes no further once the home or the sellers have changed under it (the offer's own details are already checked so, 021)
create function public.guard_doc_facts() returns trigger language plpgsql security definer set search_path = public as $$
declare d public.offer_drafts; o public.property_offers;
begin
  if tg_table_name = 'offer_signings' then if new.round_no <> 1 then return new; end if; end if;
  select * into d from public.offer_drafts where id = new.draft_id; select * into o from public.property_offers where id = d.offer_id;
  if o.doc->>'kind' = 'sale' and (d.edits#>>'{items,doc_print}') is distinct from public.doc_print(o.property_id, o.id) then raise exception 'The home or the sellers have changed since this draft. Make it again first'; end if;
  return new;
end $$;
create trigger guard_doc_facts before insert on public.offer_draft_approvals for each row execute function public.guard_doc_facts();
create trigger guard_doc_facts before insert on public.offer_signings for each row execute function public.guard_doc_facts();

-- ── 4. Tim's side ──────────────────────────────────────────────────────────────
-- the home: the one on file, or the one at this address, else a new one that is only on record. No lead, no timeline, nothing sent. Tapping twice starts one
create function public.agent_doc_home(p_property uuid, p_address text) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); pid uuid := p_property; mk boolean := false; h public.properties;
begin
  if pid is null then
    if length(public.lead_addr(p_address)) < 5 then raise exception 'Type the address first'; end if;
    select property_id, made into pid, mk from public.lead_property_for(p_address);
  end if;
  select * into h from public.properties where id = pid for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  if h.doc_draft is null then update public.properties set doc_draft = jsonb_build_object('v', 1, 'kind', 'sale', 'by', me, 'at', now()) where id = pid; end if;
  return public.doc_row(pid, null) || jsonb_build_object('made', mk);
end $$;
create function public.agent_doc_read(p_property uuid, p_offer uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.offer_agent();
  if p_offer is null and not exists (select 1 from public.properties where id = p_property and doc_draft is not null)
    or p_offer is not null and not exists (select 1 from public.property_offers where id = p_offer and property_id = p_property and doc is not null) then return null; end if;
  return public.doc_row(p_property, p_offer);
end $$;
-- Home and sellers, a box at a time as he leaves each. p: what he changed; p_was: what each was when he started. If something else changed one meanwhile, nothing
-- is saved and he is asked which to keep, as everywhere else (113)
create function public.agent_doc_save(p_property uuid, p_offer uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); o public.property_offers; h public.properties; cur jsonb; st jsonb := '{}'; k text; d jsonb; s jsonb; n int := 0; ids uuid[] := '{}'; sid uuid; nm text; em text; w public.property_people;
begin
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or length(p::text) > 20000 then raise exception 'Nothing to save'; end if;
  -- the offer first, then the home: the order everything else takes them in
  if p_offer is not null then
    select * into o from public.property_offers where id = p_offer for update;
    if o.id is null or o.property_id is distinct from p_property or o.doc->>'kind' is distinct from 'sale' then raise exception 'No such agreement'; end if;
  end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  d := case when p_offer is null then h.doc_draft else o.doc end; if d is null then raise exception 'No such agreement'; end if;
  cur := public.doc_facts_now(h.id, p_offer);
  -- gone to be signed: nothing on the paper changes. A seller's email isn't on it, and is where their own link goes, so that can still be put in until it is agreed
  if p_offer is not null and (exists (select 1 from public.offer_agreements x where x.offer_id = o.id) or (public.doc_row(h.id, o.id)->>'sent')::boolean and not (p - 'sellers' = '{}'::jsonb and jsonb_typeof(p->'sellers') = 'array'
      and (select jsonb_agg(jsonb_build_array(t.x->>'id', t.x->>'name') order by t.n) from jsonb_array_elements(p->'sellers') with ordinality t(x, n))
        is not distinct from (select jsonb_agg(jsonb_build_array(t.x->>'id', t.x->>'name') order by t.n) from jsonb_array_elements(cur->'sellers') with ordinality t(x, n)))) then
    raise exception 'This has gone to be signed, so the home and the sellers can''t change'; end if;
  for k in select jsonb_object_keys(p) loop
    if not cur ? k then raise exception 'Nothing to save'; end if;
    if cur->k is distinct from p_was->k and cur->k is distinct from p->k then st := st || jsonb_build_object(k, cur->k); end if;
  end loop;
  if st <> '{}'::jsonb then return jsonb_build_object('ok', false, 'stale', st); end if;

  if p ? 'address' and public.lead_addr(p->>'address') <> public.lead_addr(h.address) then
    nm := public.lead_addr(p->>'address');
    if not h.profile_only or exists (select 1 from public.leads l where l.property_id = h.id) then raise exception 'The address of a home on file is changed on its own page'; end if;
    if length(nm) < 5 or length(nm) > 300 then raise exception 'Type the address first'; end if;
    perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(nm)));
    if exists (select 1 from public.properties x where x.id <> h.id and lower(public.lead_addr(x.address)) = lower(nm)) then raise exception 'That address is already on file. Start again and choose it'; end if;
    update public.properties set address = nm where id = h.id;
  end if;
  foreach k in array array['legal', 'title'] loop
    continue when not p ? k;
    nm := coalesce(public.offer_txt(p, k, case k when 'legal' then 1000 else 200 end, false, case k when 'legal' then 'the legal description' else 'the title' end), '');
    d := d || jsonb_build_object(k, nm);
    -- the home's own fact too, as his own entry on its profile. Emptied here, the home keeps what it had
    if nm <> '' and nm <> btrim(coalesce(case k when 'legal' then h.legal_description else h.title_ref end, '')) then perform public.agent_profile_set(h.id, case k when 'legal' then 'legal_description' else 'title_ref' end, to_jsonb(nm)); end if;
  end loop;
  if p ? 'lawyer' then
    if jsonb_typeof(p->'lawyer') is distinct from 'object' then raise exception 'Please check the sellers'' lawyer'; end if;
    s := jsonb_strip_nulls(jsonb_build_object('firm', public.offer_txt(p->'lawyer', 'firm', 200, false, 'the firm'), 'person', public.offer_txt(p->'lawyer', 'person', 200, false, 'the lawyer''s name'),
      'email', lower(public.offer_txt(p->'lawyer', 'email', 254, false, 'the lawyer''s email')), 'phone', public.offer_txt(p->'lawyer', 'phone', 40, false, 'the lawyer''s phone')));
    if not public.offer_email_ok(s->>'email') then raise exception 'Please check the lawyer''s email'; end if;
    d := case when s = '{}'::jsonb then d - 'lawyer' else d || jsonb_build_object('lawyer', s) end;
  end if;
  if p ? 'holder' then
    if coalesce(p->>'holder', '') not in ('', 'nzret', 'vendor_lawyer') then raise exception 'Choose who holds the deposit'; end if;
    d := case when coalesce(p->>'holder', '') = '' then d - 'holder' else d || jsonb_build_object('holder', p->>'holder') end;
  end if;
  if p ? 'sellers' then
    if jsonb_typeof(p->'sellers') is distinct from 'array' then raise exception 'Please check the sellers'; end if;
    if jsonb_array_length(p->'sellers') > 12 then raise exception 'Up to 12 sellers'; end if;
    for s in select * from jsonb_array_elements(p->'sellers') loop
      if jsonb_typeof(s) <> 'object' or coalesce(s->>'id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Please check the sellers'; end if;
      sid := (s->>'id')::uuid; if sid = any (ids) then raise exception 'Please check the sellers'; end if;
      nm := coalesce(regexp_replace(public.offer_txt(s, 'name', 200, false, 'the seller''s name'), '\s+', ' ', 'g'), ''); em := coalesce(public.offer_txt(s, 'email', 254, false, 'the seller''s email'), '');
      select * into w from public.property_people where id = sid;
      if w.id is not null and w.property_id is distinct from h.id then raise exception 'Please check the sellers'; end if;
      if w.id is null and nm = '' and em = '' then continue; end if;   -- a row not filled in yet
      if nm = '' and w.legal_name <> '' then raise exception 'Type the seller''s full legal name, or take them off'; end if;
      if not public.offer_email_ok(nullif(em, '')) then raise exception 'Please check %''s email', coalesce(nullif(nm, ''), 'the seller'); end if;
      n := n + 1; ids := ids || sid;
      if w.id is null then insert into public.property_people (id, property_id, position, legal_name, email, role, source, name_from) values (sid, h.id, n, nm, em, 'owner', 'doc', 'agent');
      elsif (w.legal_name, w.email, w.position, w.role) is distinct from (nm, em, n, 'owner') then
        update public.property_people set legal_name = nm, email = em, position = n, role = 'owner', name_from = case when legal_name is distinct from nm then 'agent' else name_from end where id = sid; end if;
    end loop;
    -- taken off: one typed here by mistake goes, one who was already on file is kept as a past owner
    delete from public.property_people q where q.property_id = h.id and q.role = 'owner' and q.source = 'doc' and not q.id = any (ids) and q.user_id is null
      and not exists (select 1 from public.offer_signers x where x.person_id = q.id) and not exists (select 1 from public.first_visit_people x where x.property_person_id = q.id);
    update public.property_people set role = 'former' where property_id = h.id and role = 'owner' and not id = any (ids);
  end if;

  if p_offer is null then update public.properties set doc_draft = d where id = h.id and doc_draft is distinct from d;
  else
    perform set_config('offers.fn', 'on', true);
    update public.property_offers set doc = d where id = o.id and doc is distinct from d;
    if public.doc_facts_now(h.id, o.id) is distinct from cur then
      insert into public.offer_events (property_id, offer_id, actor, kind, detail) values (h.id, o.id, me, 'doc_changed', jsonb_build_object('before', cur, 'after', public.doc_facts_now(h.id, o.id))); end if;
    perform set_config('offers.fn', '', true);
  end if;
  return jsonb_build_object('ok', true) || public.doc_row(h.id, p_offer);
end $$;
-- the offer he fills in: added as any offer Tim fills in, with this home's words moved onto it. p_key: one tap, one offer
create function public.agent_doc_offer(p_property uuid, p_offer jsonb, p_key uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare me text := public.offer_agent(); h public.properties; f jsonb; oid uuid;
begin
  if p_key is null then raise exception 'Nothing was sent'; end if;
  select * into h from public.properties where id = p_property for update;
  if h.id is null then raise exception 'No such property'; end if;
  select id into oid from public.property_offers where property_id = h.id and doc->>'key' = p_key::text; if oid is not null then return oid; end if;
  if h.doc_draft is null then raise exception 'Start this one in Doc signer first'; end if;
  if public.property_is_removed(h.id) then raise exception 'That address is a property file in Removed. Put it back first'; end if;
  f := public.doc_facts_now(h.id, null);
  oid := public.agent_offer_add(h.id, p_offer);
  perform set_config('offers.fn', 'on', true); perform set_config('offers.doc_new', oid::text, true);
  update public.property_offers set doc = h.doc_draft || jsonb_build_object('legal', f->>'legal', 'title', f->>'title', 'key', p_key) where id = oid;
  perform set_config('offers.doc_new', '', true); perform set_config('offers.fn', '', true);
  update public.properties set doc_draft = null where id = h.id;
  return oid;
end $$;
-- one got ready and not wanted: off the list. The home and its people stay on record
create function public.agent_doc_drop(p_property uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.offer_agent();
  update public.properties set doc_draft = null where id = p_property and doc_draft is not null;
end $$;

-- ── 5. Who may call what ───────────────────────────────────────────────────────
revoke all on function public.doc_listed(uuid), public.doc_facts_now(uuid, uuid), public.doc_print(uuid, uuid), public.doc_row(uuid, uuid), public.guard_doc_facts(),
  public.agent_doc_home(uuid, text), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) from public, anon, authenticated;
grant execute on function public.agent_doc_home(uuid, text), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid) to authenticated;
