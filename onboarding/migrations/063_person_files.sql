-- 063: Lead photos and documents, part 2: a buyer's files with the person, and picking the card picture. NOT applied.
--
-- Tim's decisions (his own words, recorded in the central build plan):
--   * 9 December 2026: "A lead needs to have images and documents filed against it, and should have an image on the card. Use existing
--     upload machinery".
--   * 10 December 2026, 3:46pm: a buyer lead's pictures and documents are filed "With the person"; a lead's files "Carry over, private".
--   * 11 December 2026, 7:48pm: yes to the card showing the newest photo unless he picks one; yes to two parts (seller leads first, page
--     only, live 11 December; then buyers' files with the person and picking the card picture); "the goal is create buyer seller matching,
--     before the property is even listed".
--
-- What changes (additive; nothing is dropped, no row is changed, no signed record, signature or fingerprint is touched):
--   * The one photos and documents store (property_documents) can hold a file that sits with a person in place of a property:
--     property_id may now be empty, and the new contact_id names the person. Every row has exactly one of the two. A person's file is
--     only ever a photo, a post or listing screenshot or a plain document (kind Other); it is only one Tim uploaded; it is never shared
--     with anyone, never part of an inspection and never read by the document reader. It is stored under people/<person>/photos or
--     people/<person>/docs in the same private bucket, and where it is kept never changes.
--   * property_document_events (the store's permanent record) carries the person for a person's file.
--   * agent_repo_add_person: files an uploaded item with a person, with the same checks as agent_repo_add (the phone's key, so a retry
--     never files twice; the stored file's size and type; the fingerprint).
--   * "Same person" (lead_person_join): when the duplicate record is left with nothing else and is archived, its files come across to
--     the kept person, as its notes, wants and touches already do. Only that step can change whose file it is.
--   * leads.card_doc_id: the picture Tim picked for a goal's card, set and cleared by agent_lead_card (Tim only). A seller goal picks
--     from its place's pictures; a buyer goal from the pictures of the people on it. With none picked the page shows the newest, as now.
--     agent_leads returns it while it still fits the goal (a pick whose picture was removed, or whose person has left the goal, reads as
--     none); agent_lead_get already returns every column of the lead, and the page checks the pick against the goal's own pictures.
--   * agent_repo_add: an item's key already filed with a person is refused for a property (the old comparison let a missing property through).
--
-- Who can see a person's file: Tim only. Vendors' reads (vendor_repo_list, repo_vendor_can_read) join the property, so a file with no
-- property is never in them; the export, the Quiet List, the appraisal and the offer functions all work from a property.
--
-- PART B at the end adds the storage rule for the people folder (as 016's PART B did for the properties folder).

-- ═══════════════ PART A ═══════════════

-- ───── whose file it is ─────
alter table public.property_documents alter column property_id drop not null;
alter table public.property_documents add column contact_id uuid references public.crm_contacts(id);
alter table public.property_documents add constraint property_documents_owner_check check ((property_id is null) <> (contact_id is null));
create index property_documents_contact on public.property_documents (contact_id) where contact_id is not null;
comment on column public.property_documents.contact_id is 'The person this file sits with, in place of a property (063). Exactly one of property_id and contact_id is set.';

alter table public.property_document_events alter column property_id drop not null;
alter table public.property_document_events add column contact_id uuid references public.crm_contacts(id);
alter table public.property_document_events add constraint property_document_events_owner_check check (property_id is not null or contact_id is not null);
create index property_document_events_contact on public.property_document_events (contact_id, at) where contact_id is not null;
comment on column public.property_document_events.contact_id is 'The person, for a record about a person''s file (063).';

-- the kinds a person's file may be
create or replace function public.repo_person_kinds() returns text[] language sql immutable set search_path = public as $$
  select array['Photo', 'Post or listing screenshot', 'Other'];
$$;
revoke execute on function public.repo_person_kinds() from public, anon;
grant execute on function public.repo_person_kinds() to authenticated, service_role;

-- ───── the picture picked for a goal's card ─────
alter table public.leads add column card_doc_id uuid references public.property_documents(id);
comment on column public.leads.card_doc_id is 'The picture Tim picked for this goal''s card (063); empty means the newest. Set only by agent_lead_card.';

-- may this stored item be this goal's card picture? a photo or post screenshot with a preview, not removed, on a seller goal's place or
-- with one of the people on a buyer goal (internal: agent_lead_card and lead_card_doc ask it)
create or replace function public.lead_card_fits(p_lead uuid, p_doc uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.leads l join public.property_documents d on d.id = p_doc
    where l.id = p_lead and d.archived_at is null and d.thumb_path is not null and d.kind in ('Photo', 'Post or listing screenshot')
      and ((l.kind = 'seller' and d.property_id is not null and d.property_id = l.property_id)
        or (l.kind = 'buyer' and d.contact_id is not null and (d.contact_id = l.contact_id or exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = d.contact_id)))));
$$;
-- the goal's picked card picture while it still fits (a pick whose picture was removed, or whose person has left the goal, reads as none)
create or replace function public.lead_card_doc(p_lead uuid) returns uuid language sql stable security definer set search_path = public as $$
  select l.card_doc_id from public.leads l where l.id = p_lead and l.card_doc_id is not null and public.lead_card_fits(l.id, l.card_doc_id);
$$;
-- the record a person was joined to by "Same person" (following each join, at most 8), or the person themself
create or replace function public.person_kept(p_contact uuid) returns uuid language plpgsql stable security definer set search_path = public as $$
declare cur uuid := p_contact; nxt uuid; c public.crm_contacts; i int := 0;
begin
  loop
    select * into c from public.crm_contacts where id = cur;
    if c.id is null or c.archived_at is null or i >= 8 then return cur; end if;
    if coalesce(c.custom->>'joined_to', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return cur; end if;
    select x.id into nxt from public.crm_contacts x where x.id = (c.custom->>'joined_to')::uuid;
    if nxt is null or nxt = cur then return cur; end if;
    cur := nxt; i := i + 1;
  end loop;
end $$;
revoke all on function public.lead_card_fits(uuid, uuid), public.lead_card_doc(uuid), public.person_kept(uuid) from public, anon, authenticated;

-- ───── the store's guard (guard_property_document from its live 016 body; lines added or changed marked 063) ─────
create or replace function public.guard_property_document() returns trigger language plpgsql set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system');
begin
  if tg_op = 'DELETE' and old.contact_id is not null then raise exception 'A person''s photos and documents are kept. Remove one with Remove, which archives it'; end if;   -- 063
  if tg_op = 'DELETE' then
    raise exception 'Items on a property file are kept. Remove one with Remove, which archives it';
  end if;
  new.folder := (select k.folder from public.repo_kinds k where k.kind = new.kind);
  if (new.property_id is null) = (new.contact_id is null) then raise exception 'A file sits on one property or with one person'; end if;   -- 063
  if new.contact_id is not null then   -- 063: a person's file (a buyer's photos, screenshots and documents)
    if new.bucket <> 'property-files' or new.source <> 'uploaded' then raise exception 'A person''s file is one added from their page or their goal'; end if;   -- 063
    if new.kind is null or not (new.kind = any (public.repo_person_kinds())) then raise exception 'A person''s file is a photo, a screenshot or a document'; end if;   -- 063
    if new.shared_at is not null then raise exception 'A person''s file is never shared'; end if;   -- 063
    if new.inspection_id is not null then raise exception 'A person''s file is not part of an inspection'; end if;   -- 063
    if new.read_result is not null then raise exception 'A person''s file is kept, not read'; end if;   -- 063
    if tg_op = 'INSERT' and (new.path !~ ('^people/' || new.contact_id::text || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.path ~ '/\.\.?$') then raise exception 'A file must sit in its own person''s folder'; end if;   -- 063
    if new.thumb_path is not null and (new.thumb_path !~ ('^people/' || split_part(new.path, '/', 2) || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.thumb_path ~ '/\.\.?$') then raise exception 'A preview must sit beside its file'; end if;   -- 063
  else   -- 063
  if new.bucket = 'property-files' and new.path not like 'properties/' || new.property_id::text || '/%' then
    raise exception 'A file must sit in its own property''s folder';
  end if;
  if new.thumb_path is not null and new.thumb_path not like 'properties/' || new.property_id::text || '/%' then
    raise exception 'A preview must sit in its own property''s folder';
  end if;
  end if;   -- 063
  if tg_op = 'INSERT' then
    if new.shared_at is not null or new.archived_at is not null then raise exception 'Share or remove an item after it is filed'; end if;
    new.shared_by := null; new.archived_by := null; new.updated_at := now();
    return new;
  end if;
  -- a signed document the system filed is kept exactly as it is
  if old.source = 'generated' and (to_jsonb(new) - 'updated_at' - 'folder') is distinct from (to_jsonb(old) - 'updated_at' - 'folder') then
    raise exception 'A signed document is kept exactly as it was filed';
  end if;
  if new.id <> old.id or new.property_id <> old.property_id or new.path <> old.path or new.bucket <> old.bucket or new.source <> old.source
     or new.property_id is distinct from old.property_id   -- 063 (the line above misses an empty property: a file never moves between a property and a person either)
     or (new.contact_id is distinct from old.contact_id and not (old.contact_id is not null and new.contact_id is not null and coalesce(current_setting('app.person_join', true), '') = 'on'))   -- 063: only "Same person" moves a person's files
     or new.created_at <> old.created_at or new.created_by is distinct from old.created_by
     or new.client_key is distinct from old.client_key or new.inspection_id is distinct from old.inspection_id
     or (old.thumb_path is not null and new.thumb_path is distinct from old.thumb_path)
     or (old.sha256 is not null and new.sha256 is distinct from old.sha256)
     or (old.size_bytes is not null and new.size_bytes is distinct from old.size_bytes)
     or (old.mime_type is not null and new.mime_type is distinct from old.mime_type)
     or (old.taken_at is not null and new.taken_at is distinct from old.taken_at) then
    raise exception 'Where a file is kept, what it is and its fingerprint can''t change';
  end if;
  if new.bucket = 'property-files' and not exists (select 1 from public.repo_kinds k where k.kind = new.kind) then
    raise exception 'Choose a kind from the list';
  end if;
  -- removing unshares it; restoring does not share it again
  if new.archived_at is not null and old.archived_at is null then new.shared_at := null; new.shared_by := null; new.archived_by := who; end if;
  if new.archived_at is null then new.archived_by := null; end if;
  if new.shared_at is not null then
    if new.archived_at is not null then raise exception 'A removed item can''t be shared'; end if;
    if new.bucket <> 'property-files' then raise exception 'Only a file added under Photos and documents can be shared'; end if;
    if not public.repo_shareable(new.kind, new.source) then raise exception 'This kind of item is never shared with the vendors'; end if;
    if old.shared_at is null then new.shared_by := who; else new.shared_at := old.shared_at; new.shared_by := old.shared_by; end if;
  else new.shared_by := null; end if;
  new.updated_at := now();
  return new;
end $$;

-- ───── the store's record of what happened (log_property_document from its live 016 body; lines changed marked 063 or carrying contact_id) ─────
create or replace function public.log_property_document() returns trigger language plpgsql security definer set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system'); ch jsonb := '{}'::jsonb; k text;
begin
  if tg_op = 'INSERT' then
    insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail)   -- 063
    values (new.property_id, new.contact_id, new.id, who, 'added', jsonb_strip_nulls(jsonb_build_object('kind', new.kind, 'name', new.name, 'source', new.source, 'sha256', new.sha256, 'size_bytes', new.size_bytes, 'inspection_id', new.inspection_id)));   -- 063
    return new;
  end if;
  foreach k in array array['kind','title','issued_on','room','caption'] loop
    if (to_jsonb(new)->k) is distinct from (to_jsonb(old)->k) then ch := ch || jsonb_build_object(k, jsonb_build_object('from', to_jsonb(old)->k, 'to', to_jsonb(new)->k)); end if;
  end loop;
  if new.contact_id is distinct from old.contact_id then ch := ch || jsonb_build_object('person', jsonb_build_object('from', old.contact_id, 'to', new.contact_id)); end if;   -- 063: "Same person" moved it
  if ch <> '{}'::jsonb then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'changed', ch); end if;   -- 063
  if old.archived_at is null and new.archived_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'archived', jsonb_build_object('was_shared', old.shared_at is not null)); end if;   -- 063
  if old.archived_at is not null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'restored'); end if;   -- 063
  if old.shared_at is null and new.shared_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'shared'); end if;   -- 063
  if old.shared_at is not null and new.shared_at is null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'unshared'); end if;   -- 063
  return new;
end $$;

-- ───── filing on a property (agent_repo_add from its live 016 body; two lines changed, marked 063) ─────
create or replace function public.agent_repo_add(p_property uuid, p_item jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k uuid; ex record; kd record; obj jsonb; th jsonb; nm text; pth text; tp text; mm text; sz bigint; sh text; iid uuid; rid uuid; photo boolean;
begin
  if not public.is_agent() then raise exception 'Only Tim can add to a property file'; end if;
  if p_item is null or jsonb_typeof(p_item) <> 'object' then raise exception 'Nothing to file'; end if;
  begin k := (p_item->>'key')::uuid; exception when others then k := null; end;
  if k is null then raise exception 'Each item needs its own key'; end if;
  select id, property_id into ex from public.property_documents where client_key = k;
  if ex.id is not null then
    if ex.property_id is distinct from p_property then raise exception '%', case when ex.property_id is null then 'That item is filed with a person' else 'That item is filed on another property' end; end if;   -- 063 (was <>: an item filed with a person has no property)
    return jsonb_build_object('id', ex.id, 'existing', true);
  end if;
  if not exists (select 1 from public.properties where id = p_property) then raise exception 'Property not found'; end if;
  select * into kd from public.repo_kinds where kind = p_item->>'kind';
  if kd.kind is null then raise exception 'Choose a kind from the list'; end if;
  photo := kd.kind = 'Photo';
  nm := left(regexp_replace(coalesce(p_item->>'name', ''), '[[:cntrl:]/\\]', '', 'g'), 200);
  if nm = '' then raise exception 'The item needs a file name'; end if;
  pth := p_item->>'path'; tp := nullif(p_item->>'thumb_path', '');
  if photo then
    if pth is distinct from 'properties/' || p_property || '/photos/' || k || '.jpg' then raise exception 'A photo is stored at its own key'; end if;
  elsif pth is null or pth !~ ('^properties/' || p_property || '/docs/' || k || '-[A-Za-z0-9._-]{1,120}$') then raise exception 'A document is stored at its own key';
  end if;
  if tp is not null and tp is distinct from 'properties/' || p_property || (case when photo then '/photos/' else '/docs/' end) || k || '.thumb.jpg' then raise exception 'A preview is stored beside its item'; end if;
  mm := p_item->>'mime_type';
  if not public.repo_mime_ok(mm) then raise exception 'That type of file isn''t accepted'; end if;
  if photo and mm <> 'image/jpeg' then raise exception 'Photos are stored as JPEG'; end if;
  begin sz := (p_item->>'size_bytes')::bigint; exception when others then sz := null; end;
  if sz is null or sz <= 0 or sz > 26214400 then raise exception 'Files can be up to 25 MB'; end if;
  sh := p_item->>'sha256';
  if sh is null or sh !~ '^[0-9a-f]{64}$' then raise exception 'The item needs its fingerprint'; end if;
  obj := public.repo_object(pth);
  if obj is null then raise exception 'The file hasn''t arrived yet'; end if;
  if (obj->>'size')::bigint is distinct from sz or (obj->>'mime') is distinct from mm then raise exception 'The stored file doesn''t match what the phone sent'; end if;
  if tp is not null then th := public.repo_object(tp); if th is null or (th->>'mime') is distinct from 'image/jpeg' then raise exception 'The preview hasn''t arrived yet'; end if; end if;
  if nullif(p_item->>'inspection_id', '') is not null then
    begin iid := (p_item->>'inspection_id')::uuid; exception when others then raise exception 'Inspection not found'; end;
    if not exists (select 1 from public.property_inspections i where i.id = iid and i.property_id = p_property) then raise exception 'That inspection is of another property'; end if;
  end if;
  begin
    insert into public.property_documents (property_id, kind, name, title, path, thumb_path, bucket, source, created_by, mime_type, size_bytes, sha256,
      client_key, inspection_id, room, caption, issued_on, taken_at, width, height)
    values (p_property, kd.kind, nm, left(nullif(trim(coalesce(p_item->>'title', '')), ''), 200), pth, tp, 'property-files', 'uploaded', coalesce(auth.jwt()->>'email', 'agent'), mm, sz, sh,
      k, iid, left(nullif(trim(coalesce(p_item->>'room', '')), ''), 60), left(nullif(trim(coalesce(p_item->>'caption', '')), ''), 1000),
      case when coalesce(p_item->>'issued_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then (p_item->>'issued_on')::date end,
      case when coalesce(p_item->>'taken_at', '') ~ '^\d{4}-\d{2}-\d{2}T' then (p_item->>'taken_at')::timestamptz end,
      case when coalesce(p_item->>'width', '') ~ '^\d{1,5}$' then (p_item->>'width')::int end,
      case when coalesce(p_item->>'height', '') ~ '^\d{1,5}$' then (p_item->>'height')::int end)
    returning id into rid;
  exception when unique_violation then
    select id, property_id into ex from public.property_documents where client_key = k;
    if ex.property_id is distinct from p_property then raise exception '%', case when ex.property_id is null then 'That item is filed with a person' else 'That item is filed on another property' end; end if;   -- 063 (was <>: an item filed with a person has no property)
    return jsonb_build_object('id', ex.id, 'existing', true);
  end;
  return jsonb_build_object('id', rid, 'existing', false);
end $$;

-- ───── "Same person" (lead_person_join from its live 061 body; four lines added, marked 063) ─────
create or replace function public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid) returns void language plpgsql security definer set search_path = public as $$
declare d public.lead_people; t public.lead_people; l public.leads; w public.crm_profiles; gone boolean; said text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if p_lead is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update;   -- 063: a file being filed with either waits for the join, and the join for it
  select * into l from public.leads where id = p_lead;
  select * into d from public.lead_people where lead_id = p_lead and contact_id = p_dup for update;
  select * into t from public.lead_people where lead_id = p_lead and contact_id = p_target for update;
  if d.id is not null and t.id is not null then
    -- both are on this lead: the duplicate's row (and its person_links row, which may be the doubt being resolved) becomes the
    -- target's; the target's own second row goes
    delete from public.person_links where source = 'lead_person' and source_id = t.id;
    delete from public.lead_people where id = t.id;
    update public.lead_people set contact_id = p_target, part = t.part, connect_first = d.connect_first or t.connect_first where id = d.id;
  elsif d.id is not null then
    update public.lead_people set contact_id = p_target where id = d.id;
  end if;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead_person' and source_id = d.id and contact_id = p_dup;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead' and source_id = p_lead and contact_id = p_dup;
  update public.leads set contact_id = p_target where id = p_lead and contact_id = p_dup;
  perform public.lead_stamp_connected(p_lead);   -- (R2) joined onto a contact: the goal is connected
  update public.leads set told_by_contact_id = p_target where id = p_lead and told_by_contact_id = p_dup;
  update public.crm_tasks set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  update public.crm_communication_links x set contact_id = p_target where x.lead_id = p_lead and x.contact_id = p_dup
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  -- this goal's own "what they want" belongs to the goal
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  -- an owner link the duplicate had from this lead's place goes to the target (never reviving a link a file ended)
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    -- (F3) and the duplicate's own ends, unless another goal of theirs is at the same place
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  -- (F1) the same test the resolve uses to archive the duplicate: nothing left that names them
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  -- what they want: a person-level want moves to the target when the target has none of that kind; otherwise it goes onto this goal if
  -- the goal has none; otherwise every filled field is written into the kept person's notes under a dated line, and the row stays on the
  -- archived record (two records can share a name, so the words never name them: "the record joined on <date>")
  for w in select * from public.crm_profiles where contact_id = p_dup and lead_id is null loop
    if not exists (select 1 from public.crm_profiles x where x.contact_id = p_target and x.lead_id is null and x.profile_type = w.profile_type) then
      update public.crm_profiles set contact_id = p_target where id = w.id;
    elsif not exists (select 1 from public.crm_profiles x where x.lead_id = p_lead) and w.profile_type = (case when l.kind = 'seller' then 'seller' else 'buyer' end) then
      update public.crm_profiles set contact_id = p_target, lead_id = p_lead where id = w.id;
    else
      -- (T2) each appended line reads on its own even once a save turns the line breaks into spaces: a dated label, a full stop at the end
      said := concat_ws('; ', 'motivation ' || nullif(btrim(w.motivation), ''), 'timeframe ' || nullif(btrim(w.timeframe), ''), 'price hopes $' || to_char(w.price_expectation, 'FM999,999,999'),
        'price from $' || to_char(w.price_min, 'FM999,999,999'), 'price to $' || to_char(w.price_max, 'FM999,999,999'), 'areas ' || nullif(array_to_string(w.suburbs, ', '), ''),
        'bedrooms at least ' || w.bedrooms_min, 'note ' || nullif(btrim(coalesce(nullif(w.criteria->>'note', ''), w.notes, '')), ''));
      if coalesce(said, '') <> '' then
        update public.crm_contacts set notes = concat_ws(E'\n', nullif(notes, ''), 'From the record joined on ' || dt || ', what they want as a ' || w.profile_type || ': ' || rtrim(said, '. ') || '.') where id = p_target;
      end if;
    end if;
  end loop;
  -- the goal-level wants of goals no longer theirs are already the goal's (moved above with each goal)
  -- the people around them, both ways (never pointing at the kept person themself, never repeating one already there)
  update public.crm_relationships r set from_contact_id = p_target where r.from_contact_id = p_dup and r.to_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.from_contact_id = p_target and x.to_contact_id = r.to_contact_id and x.relationship = r.relationship);
  update public.crm_relationships r set to_contact_id = p_target where r.to_contact_id = p_dup and r.from_contact_id <> p_target
     and not exists (select 1 from public.crm_relationships x where x.to_contact_id = p_target and x.from_contact_id = r.from_contact_id and x.relationship = r.relationship);
  -- notes: appended under a dated line, never overwritten
  update public.crm_contacts t2 set notes = concat_ws(E'\n', nullif(t2.notes, ''), 'From the record joined on ' || dt || ', their notes: ' || rtrim(btrim(d2.notes), '. ') || '.')
    from public.crm_contacts d2 where t2.id = p_target and d2.id = p_dup and coalesce(btrim(d2.notes), '') <> '';
  -- tags: the union
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  -- places they own that Tim typed from Relab (the resolve then ends the duplicate's links)
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
  select p_target, x.property_id, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.source = 'relab_tim'
  on conflict (contact_id, property_id, role) do nothing;
  -- touches, steps and "told you about it" anywhere else
  update public.crm_communication_links x set contact_id = p_target where x.contact_id = p_dup
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  update public.crm_tasks set contact_id = p_target where contact_id = p_dup;
  update public.leads set told_by_contact_id = p_target where told_by_contact_id = p_dup;
  -- 063: their photos and documents come across too (the records; where each file is kept never changes)
  perform set_config('app.person_join', 'on', true);   -- 063
  update public.property_documents set contact_id = p_target where contact_id = p_dup;   -- 063
  perform set_config('app.person_join', 'off', true);   -- 063
  -- the archived record says who it was joined to (its page links there)
  update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_target) where id = p_dup;
end $$;

-- ───── the Leads list (agent_leads from its live 061 body; one line added, marked 063) ─────
create or replace function public.agent_leads() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
      -- 061: the person's relationship (the Connected mark), the goal's people with their parts, and any "Same person?" waiting on them
      || jsonb_build_object('relationship', c.relationship, 'people', public.lead_people_json(l.id), 'doubts', public.lead_doubts_json(l.id))
      || jsonb_build_object('card_doc_id', public.lead_card_doc(l.id))   -- 063: the picture Tim picked for the card, while it is still one of the goal's pictures
      order by l.created_at desc), '[]'::jsonb)
    from public.leads l left join public.properties p on p.id = l.property_id left join public.crm_contacts c on c.id = l.contact_id);
end $$;

-- ───── filing with a person ─────
-- files an item the phone has uploaded, with a person. p_item as agent_repo_add: key, kind, title, name, path, thumb_path, mime_type,
-- size_bytes, sha256, issued_on, caption, taken_at, width, height. The same key again returns the same row (a retry after the answer
-- was lost, even if "Same person" has since moved it to the kept person), so nothing is ever filed twice; a key already used for
-- someone else's file is refused. A person who was joined to another record while the item waited on the phone: it is filed, then
-- follows them to the kept person (through each join).
create or replace function public.agent_repo_add_person(p_contact uuid, p_item jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k uuid; ex record; c public.crm_contacts; kd record; obj jsonb; th jsonb; nm text; pth text; tp text; mm text; sz bigint; sh text; rid uuid; photo boolean; tgt uuid; nxt uuid;
begin
  if not public.is_agent() then raise exception 'Only Tim can add to a person''s file'; end if;
  if p_item is null or jsonb_typeof(p_item) <> 'object' then raise exception 'Nothing to file'; end if;
  begin k := (p_item->>'key')::uuid; exception when others then k := null; end;
  if k is null then raise exception 'Each item needs its own key'; end if;
  select id, property_id, contact_id into ex from public.property_documents where client_key = k;
  if ex.id is not null then
    if ex.contact_id is null then raise exception 'That item is filed on a property'; end if;
    if ex.contact_id is distinct from p_contact and ex.contact_id is distinct from public.person_kept(p_contact) then raise exception 'That item is filed with another person'; end if;
    return jsonb_build_object('id', ex.id, 'existing', true);
  end if;
  select * into c from public.crm_contacts where id = p_contact for share;   -- "Same person" waits for this filing, or this for it
  if c.id is null then raise exception 'Person not found'; end if;
  select * into kd from public.repo_kinds where kind = p_item->>'kind';
  if kd.kind is null or not (kd.kind = any (public.repo_person_kinds())) then raise exception 'A person''s file is a photo, a screenshot or a document'; end if;
  photo := kd.kind = 'Photo';
  nm := left(regexp_replace(coalesce(p_item->>'name', ''), '[[:cntrl:]/\\]', '', 'g'), 200);
  if nm = '' then raise exception 'The item needs a file name'; end if;
  pth := p_item->>'path'; tp := nullif(p_item->>'thumb_path', '');
  if photo then
    if pth is distinct from 'people/' || p_contact || '/photos/' || k || '.jpg' then raise exception 'A photo is stored at its own key'; end if;
  elsif pth is null or pth !~ ('^people/' || p_contact || '/docs/' || k || '-[A-Za-z0-9._-]{1,120}$') then raise exception 'A document is stored at its own key';
  end if;
  if tp is not null and tp is distinct from 'people/' || p_contact || (case when photo then '/photos/' else '/docs/' end) || k || '.thumb.jpg' then raise exception 'A preview is stored beside its item'; end if;
  mm := p_item->>'mime_type';
  if not public.repo_mime_ok(mm) then raise exception 'That type of file isn''t accepted'; end if;
  if photo and mm <> 'image/jpeg' then raise exception 'Photos are stored as JPEG'; end if;
  begin sz := (p_item->>'size_bytes')::bigint; exception when others then sz := null; end;
  if sz is null or sz <= 0 or sz > 26214400 then raise exception 'Files can be up to 25 MB'; end if;
  sh := p_item->>'sha256';
  if sh is null or sh !~ '^[0-9a-f]{64}$' then raise exception 'The item needs its fingerprint'; end if;
  obj := public.repo_object(pth);
  if obj is null then raise exception 'The file hasn''t arrived yet'; end if;
  if (obj->>'size')::bigint is distinct from sz or (obj->>'mime') is distinct from mm then raise exception 'The stored file doesn''t match what the phone sent'; end if;
  if tp is not null then th := public.repo_object(tp); if th is null or (th->>'mime') is distinct from 'image/jpeg' then raise exception 'The preview hasn''t arrived yet'; end if; end if;
  begin
    insert into public.property_documents (contact_id, kind, name, title, path, thumb_path, bucket, source, created_by, mime_type, size_bytes, sha256,
      client_key, caption, issued_on, taken_at, width, height)
    values (p_contact, kd.kind, nm, left(nullif(trim(coalesce(p_item->>'title', '')), ''), 200), pth, tp, 'property-files', 'uploaded', coalesce(auth.jwt()->>'email', 'agent'), mm, sz, sh,
      k, left(nullif(trim(coalesce(p_item->>'caption', '')), ''), 1000),
      case when coalesce(p_item->>'issued_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then (p_item->>'issued_on')::date end,
      case when coalesce(p_item->>'taken_at', '') ~ '^\d{4}-\d{2}-\d{2}T' then (p_item->>'taken_at')::timestamptz end,
      case when coalesce(p_item->>'width', '') ~ '^\d{1,5}$' then (p_item->>'width')::int end,
      case when coalesce(p_item->>'height', '') ~ '^\d{1,5}$' then (p_item->>'height')::int end)
    returning id into rid;
  exception when unique_violation then
    select id, property_id, contact_id into ex from public.property_documents where client_key = k;
    if ex.contact_id is null then raise exception 'That item is filed on a property'; end if;
    if ex.contact_id is distinct from p_contact and ex.contact_id is distinct from public.person_kept(p_contact) then raise exception 'That item is filed with another person'; end if;
    return jsonb_build_object('id', ex.id, 'existing', true);
  end;
  -- joined to another record while this waited on the phone: the file follows them to the kept person. The kept person may be in the
  -- middle of a join themself: wait for it (the lock), then look again
  tgt := public.person_kept(c.id);
  if tgt is distinct from c.id then
    for i in 1..4 loop
      perform 1 from public.crm_contacts where id = tgt for share;
      nxt := public.person_kept(tgt);
      exit when nxt = tgt;
      tgt := nxt;
    end loop;
    perform set_config('app.person_join', 'on', true);
    update public.property_documents set contact_id = tgt where id = rid;
    perform set_config('app.person_join', 'off', true);
  end if;
  return jsonb_build_object('id', rid, 'existing', false);
end $$;
revoke execute on function public.agent_repo_add_person(uuid, jsonb) from public, anon;
grant execute on function public.agent_repo_add_person(uuid, jsonb) to authenticated;

-- ───── picking the card picture ─────
-- the picture for a goal's card: one of the photos or post screenshots on a seller goal's place, or with one of the people on a buyer
-- goal. p_doc empty clears the pick (the card goes back to the newest). A removed picture can't be picked; the page falls back to the
-- newest when a picked one is later removed.
create or replace function public.agent_lead_card(p_id uuid, p_doc uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; d public.property_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if p_doc is null then
    update public.leads set card_doc_id = null where id = l.id and card_doc_id is not null;
    return jsonb_build_object('id', l.id, 'card_doc_id', null);
  end if;
  select * into d from public.property_documents where id = p_doc;
  if d.id is null or d.archived_at is not null then raise exception 'Picture not found'; end if;
  if d.thumb_path is null or d.kind is null or d.kind not in ('Photo', 'Post or listing screenshot') then raise exception 'Choose a photo or a screenshot'; end if;
  if not public.lead_card_fits(l.id, d.id) then raise exception 'That picture is not on this goal'; end if;
  update public.leads set card_doc_id = d.id where id = l.id and card_doc_id is distinct from d.id;
  return jsonb_build_object('id', l.id, 'card_doc_id', d.id);
end $$;
revoke execute on function public.agent_lead_card(uuid, uuid) from public, anon;
grant execute on function public.agent_lead_card(uuid, uuid) to authenticated;

-- ═══════════════ PART B: the storage rule for the people folder ═══════════════
-- Tim adds files under people/<person>/docs or photos in the private property-files bucket, as he does under properties/. He already
-- reads the whole bucket (repo_agent_read); nobody overwrites or deletes a file (no update or delete policy); vendors have no policy.
create policy repo_agent_add_person on storage.objects for insert to authenticated with check (bucket_id = 'property-files' and public.is_agent()
  and (storage.foldername(name))[1] = 'people' and (storage.foldername(name))[3] in ('docs', 'photos'));
