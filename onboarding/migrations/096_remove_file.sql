-- 096: removing a property file that has guff on it (DATA-CARE-PLAN.md, Part 3; Tim said yes to the drawing). A holding number.
--
-- Tim's rule: a file can be removed when it only holds things he put there and nobody else has seen. A removed file is hidden, never
-- wiped, and comes back whole within 30 days (058's record_shelf, unchanged).
--
-- 1. property_doc_block(document): '' when a document is Tim's own and nobody else has seen it, or why it keeps the file. His own means
--    filed by an agent's sign-in, and the "added" line of its history says so too. Never shared (now or ever), never sent out in an export,
--    not made by the system, not a signed or formal paper, and not used by a sent appraisal, a form, an offer or a listing. When who filed
--    it can't be told, it keeps the file.
-- 2. property_remove_block (replaced; last file 058, the same as live): the document check now asks (1), and history keeps a file unless
--    every line is of a kind named here as Tim's own. Every other check is word for word as strict as 058, and only its reason now names
--    the thing. New since 058 and checked too: a client's comment on the timeline (073), their answers (028, 050), and what they did on
--    an appraisal (037, 049, 050, 070). Rooms (031), the timeline and its steps (073, 075) and public records looked up are Tim's own. A
--    client who has signed in and been linked to the file keeps it (058's check, as strict as before). Someone only named on it with an email
--    could open it too and leaves no trace of having done so: they don't keep it, and property_goes_with names them with that email. Homes for sale (065, 067) aren't on a property file.
-- 3. property_goes_with(property): what goes with it, counted and named, and what stays. No touch is on that list, ever: Tim's notes of
--    calls and visits (crm_communications and their tags) stay where they are.
-- 4. agent_property_removable (replaced; last file 058): also gives that list, and a mark of what it was made from (seen).
-- 5. agent_property_remove(property, seen): removes the file only when nothing has been added or taken away since Tim looked; otherwise
--    nothing changes and the list comes back to be shown again. It uses agent_property_shelve, so there is still one way to remove.
-- 6. agent_property_shelve (replaced; last file 058): the list is kept with the shelf row, so Removed can say it again.
-- 7. A removed file's documents and photos are not read anywhere else while it is in Removed: one more read rule on property_documents,
--    the same way 058 hides the file itself.
-- Additive: no table, no column; nothing is dropped. No signed record, signature, fingerprint or guard changes.

do $$ begin
  if to_regclass('public.buyer_plans') is null or to_regclass('public.area_reports') is null then raise exception 'Buyer development (085) and area reports (086) go live before this one'; end if;
end $$;

create function public.shelf_day(p_at timestamptz) returns text language sql stable set search_path = public as $$
  select to_char(p_at at time zone 'Pacific/Auckland', 'FMDD FMMonth') || case when extract(year from p_at at time zone 'Pacific/Auckland') <> extract(year from now() at time zone 'Pacific/Auckland')
    then to_char(p_at at time zone 'Pacific/Auckland', ' YYYY') else '' end
$$;
revoke all on function public.shelf_day(timestamptz) from public, anon, authenticated;

create function public.property_doc_block(p_doc uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare d public.property_documents; nm text; words text; mine boolean;
begin
  select * into d from public.property_documents where id = p_doc;
  if not found then return ''; end if;
  nm := case when d.kind = 'Photo' then 'A photo' else '"' || left(coalesce(nullif(btrim(d.title), ''), nullif(btrim(d.kind), ''), d.name), 80) || '"' end;
  if d.source = 'generated' then return nm || ' came from a signing'; end if;
  if d.shared_at is not null or exists (select 1 from public.property_document_events e where e.document_id = d.id and e.kind = 'shared') then
    return nm || ' has been shared with the owner';
  end if;
  -- a paper that is formal by what it is, whoever filed it. A paper dropped in to be read has a free wording for its kind, so its name is
  -- looked at too; a word that only might mean a signed paper keeps the file
  words := replace(lower(concat_ws(' ', d.kind, d.title, d.name)), '_', ' ');
  if d.kind in ('Agency agreement', 'Variation', 'Notice', 'Vendor Declaration', 'Healthy Homes checklist and statement', 'Offer', 'Identity document', 'AML record',
                'REINZ agreement blank', 'Sale and purchase agreement', 'Tenancy agreement', 'Property management agreement')
     or words ~ '(agreement|contract|signed|signature|identity|passport|licen[cs]e|power of attorney|statutory declaration|vendor declaration|authority to list|appraisal given|\maml\M|\mcdd\M|\ms ?& ?p\M|s and p\M|\mdeed\M|(?<!cross[ -])\mlease\M|listing authority)' then
    return nm || ' is a formal paper';
  end if;
  mine := exists (select 1 from public.agents a where lower(a.email) = lower(btrim(coalesce(d.created_by, ''))))
    and exists (select 1 from public.property_document_events e join public.agents a on lower(a.email) = lower(btrim(e.actor)) where e.document_id = d.id and e.kind = 'added')
    and not exists (select 1 from public.property_document_events e where e.document_id = d.id and e.kind = 'added' and not exists (select 1 from public.agents a where lower(a.email) = lower(btrim(e.actor))));
  if not mine then return 'It can''t be told who filed ' || case when d.kind = 'Photo' then 'a photo' else nm end; end if;
  -- used by something formal: a form, an offer, a sent appraisal, a listing, or an export handed on
  if exists (select 1 from public.property_forms f where f.document_id = d.id) or exists (select 1 from public.offer_blanks b where b.document_id = d.id)
     or exists (select 1 from public.appraisal_reports r join public.appraisal_views v on v.id = r.appraisal_id where r.document_id = d.id and v.status = 'sent')
     or exists (select 1 from public.ql_listings q where d.id = any (q.photo_doc_ids))
     or exists (select 1 from public.property_document_events e where e.property_id = d.property_id and e.kind = 'exported' and e.at >= d.created_at) then
    return nm || ' has been used or sent';
  end if;
  return '';
end $$;
revoke all on function public.property_doc_block(uuid) from public, anon, authenticated;

create or replace function public.property_remove_block(p_id uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare p public.properties; x text; at1 timestamptz;
begin
  select * into p from public.properties where id = p_id;
  if not found then return 'Property not found'; end if;
  if p.stage in ('signed', 'live', 'under_offer', 'sold', 'settled', 'withdrawn') then
    return 'This file has been through signing, so it can''t be removed';
  end if;
  if exists (select 1 from public.agreements a where a.property_id = p_id
        and (a.status <> 'draft' or a.sent_at is not null or a.signed_at is not null or a.countersigned_at is not null
          or exists (select 1 from public.agreement_people ap where ap.agreement_id = a.id and (ap.signed_at is not null or ap.id_verified_at is not null or ap.user_id is not null))
          or exists (select 1 from public.signatures g where g.agreement_id = a.id)
          or exists (select 1 from public.aml_files f where f.agreement_id = a.id)
          or exists (select 1 from public.lawyer_links l where l.agreement_id = a.id)
          or exists (select 1 from public.email_log e where e.agreement_id = a.id))) then
    select min(coalesce(a.sent_at, a.signed_at)) into at1 from public.agreements a where a.property_id = p_id;
    return case when at1 is not null then 'An agreement was sent for this file on ' || public.shelf_day(at1) || ', so this file can''t be removed'
      else 'An agreement on this file has been sent, signed or had an ID check, so this file can''t be removed' end;
  end if;
  if exists (select 1 from public.prelistings l where l.property_id = p_id
        and (l.status <> 'appraisal' or l.invited_at is not null or l.proceeded_at is not null or l.submitted_at is not null or l.user_id is not null)) then
    select min(l.invited_at) into at1 from public.prelistings l where l.property_id = p_id;
    return 'Questions before we meet were sent for this file' || coalesce(' on ' || public.shelf_day(at1), '') || ', so this file can''t be removed';
  end if;
  if exists (select 1 from public.property_people pp where pp.property_id = p_id and pp.user_id is not null) then
    return 'A client''s sign-in is linked to this file, so this file can''t be removed';
  end if;
  if exists (select 1 from public.appraisal_snapshots s where s.property_id = p_id)
     or exists (select 1 from public.appraisal_views v where v.property_id = p_id and v.status = 'sent') then
    select min(s.sent_at) into at1 from public.appraisal_snapshots s where s.property_id = p_id;
    return 'An appraisal was sent to the owner' || coalesce(' on ' || public.shelf_day(at1), '') || ', so this file can''t be removed';
  end if;
  if exists (select 1 from public.property_offers x where x.property_id = p_id) or exists (select 1 from public.offer_requests x where x.property_id = p_id)
     or exists (select 1 from public.offer_links x where x.property_id = p_id) or exists (select 1 from public.offer_drafts x where x.property_id = p_id)
     or exists (select 1 from public.offer_blanks x where x.property_id = p_id) or exists (select 1 from public.offer_documents x where x.property_id = p_id)
     or exists (select 1 from public.offer_signings x where x.property_id = p_id) or exists (select 1 from public.offer_agreements x where x.property_id = p_id)
     or exists (select 1 from public.offer_rounds x where x.property_id = p_id) or exists (select 1 from public.offer_holds x where x.property_id = p_id)
     or exists (select 1 from public.offer_confirm_holds x where x.property_id = p_id) or exists (select 1 from public.offer_events x where x.property_id = p_id)
     or exists (select 1 from public.offer_mail_drafts x where x.property_id = p_id) or exists (select 1 from public.offer_mail_log x where x.property_id = p_id)
     or exists (select 1 from public.offer_deposit_holders x where x.property_id = p_id) then
    return 'This file has an offer, or its offer form has been set up, so this file can''t be removed';
  end if;
  if exists (select 1 from public.property_forms f where f.property_id = p_id) then
    return 'A document after signing is on this file, so this file can''t be removed';
  end if;
  -- 096: only a document that isn't Tim's own, or that somebody else has seen, keeps the file (was: any document)
  select w.why into x from public.property_documents d, lateral (select public.property_doc_block(d.id) as why) w
   where d.property_id = p_id and w.why <> '' order by d.created_at, d.id limit 1;
  if x is not null then return x || ', so this file can''t be removed'; end if;
  if exists (select 1 from public.property_inspections i where i.property_id = p_id and i.sent_at is not null) then
    select min(i.sent_at) into at1 from public.property_inspections i where i.property_id = p_id;
    return 'A disclosures check went to the owners on ' || public.shelf_day(at1) || ', so this file can''t be removed';
  end if;
  -- 096: what a client wrote or did since 058's checks were made
  if exists (select 1 from public.timeline_comments c join public.property_timelines t on t.id = c.timeline_id where t.property_id = p_id) then
    return 'The owner has written on this file''s timeline, so this file can''t be removed';
  end if;
  if exists (select 1 from public.qa_answers q where q.property_id = p_id and q.by_vendor) or exists (select 1 from public.appraisal_priorities q where q.property_id = p_id) then
    return 'The owner has answered questions on this file, so this file can''t be removed';
  end if;
  if exists (select 1 from public.appraisal_doc_opens o where o.property_id = p_id) or exists (select 1 from public.appraisal_events o where o.property_id = p_id)
     or exists (select 1 from public.appraisal_vendor_plans o where o.property_id = p_id) then
    return 'The owner has opened an appraisal on this file, so this file can''t be removed';
  end if;
  -- 096: the kinds of history that are Tim's own and that nobody else has seen. Any other kind, or one not known today, keeps the file
  if exists (select 1 from public.property_events e where e.property_id = p_id
        and not (e.kind = 'filed_as_different'
                 or (e.kind = 'timeline_stage' and e.agreement_id is null and exists (select 1 from public.agents a where lower(a.email) = lower(btrim(e.actor)))))) then
    select max(e.at) into at1 from public.property_events e where e.property_id = p_id and e.kind not in ('filed_as_different', 'timeline_stage');
    return 'This file has a recorded history' || coalesce(' from ' || public.shelf_day(at1), '') || ', so this file can''t be removed';
  end if;
  if exists (select 1 from public.ql_listings q where q.property_id = p_id) or exists (select 1 from public.campaign_stats c where c.property_id = p_id)
     or exists (select 1 from public.buyer_feedback b where b.property_id = p_id) then
    return 'Marketing has started for this file, so this file can''t be removed';
  end if;
  return '';
end $$;
revoke all on function public.property_remove_block(uuid) from public, anon, authenticated;

-- What goes with a file: [{key, n, text, short, names}], what stays (touches, goals), and seen: a mark of exactly which records that was
-- a buyer plan (085) with something in it: one that was only opened, or emptied again, is not counted
create function public.buyer_plan_there(p_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.buyer_plans b where b.property_id = p_id and (btrim(concat(b.summary, b.headline, b.ad_line, b.vision, b.private_note)) <> '' or jsonb_array_length(b.shots || b.tips || b.targets || b.spaces) > 0))
      or exists (select 1 from public.buyer_profiles b where b.property_id = p_id and b.removed_at is null)
$$;
revoke all on function public.buyer_plan_there(uuid) from public, anon, authenticated;

create function public.property_goes_with(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare o jsonb := '[]'::jsonb; ids text := ''; n int; s text; nms jsonb; k int; g int; p public.properties;
begin
  select count(*), string_agg(f.id::text, ',' order by f.id) into n, s from public.first_visits f where f.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'visits', 'n', n, 'text', n || case when n = 1 then ' First visit' else ' First visits' end); end if; ids := ids || '|v' || coalesce(s, '');
  select count(*), string_agg(r.id::text, ',' order by r.id) into n, s from public.property_rooms r where r.property_id = p_id and r.archived_at is null and r.first_visit_id is null;
  if n > 0 then o := o || jsonb_build_object('key', 'rooms', 'n', n, 'text', n || case when n = 1 then ' room' else ' rooms' end); end if; ids := ids || '|r' || coalesce(s, '');
  select count(*), string_agg(v.id::text, ',' order by v.id) into n, s from public.appraisal_views v where v.property_id = p_id and v.status <> 'sent'
     and not exists (select 1 from public.record_shelf x where x.kind = 'appraisal' and x.record_id = v.id and x.state = 'removed');
  if n > 0 then o := o || jsonb_build_object('key', 'appraisals', 'n', n, 'text', n || case when n = 1 then ' draft appraisal' else ' draft appraisals' end); end if; ids := ids || '|a' || coalesce(s, '');
  select count(*), string_agg(a.id::text, ',' order by a.id) into n, s from public.agreements a where a.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'agreements', 'n', n, 'text', n || case when n = 1 then ' draft agreement' else ' draft agreements' end); end if; ids := ids || '|g' || coalesce(s, '');
  select count(*), string_agg(l.id::text, ',' order by l.id) into n, s from public.prelistings l where l.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'appointments', 'n', n, 'text', n || case when n = 1 then ' appointment' else ' appointments' end); end if; ids := ids || '|p' || coalesce(s, '');
  select count(*), string_agg(i.id::text, ',' order by i.id) into n, s from public.property_inspections i where i.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'checks', 'n', n, 'text', n || case when n = 1 then ' disclosures check' else ' disclosures checks' end); end if; ids := ids || '|i' || coalesce(s, '');
  select count(*) filter (where public.buyer_plan_there(p_id)), max(b.version::text) || coalesce((select string_agg(q.id::text || coalesce(q.removed_at::text, ''), ',' order by q.id) from public.buyer_profiles q where q.property_id = p_id), '') into n, s from public.buyer_plans b where b.property_id = p_id;   -- 085
  if n > 0 then o := o || jsonb_build_object('key', 'buyers', 'n', 1, 'text', '1 buyer plan'); end if; ids := ids || '|b' || coalesce(s, '');
  select count(*), string_agg(t.id::text, ',' order by t.id) into n, s from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'steps', 'n', n, 'text', n || case when n = 1 then ' timeline step' else ' timeline steps' end); end if; ids := ids || '|t' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(d.title), ''), nullif(btrim(d.kind), ''), d.name), 120) order by d.created_at, d.id) filter (where d.archived_at is null), '[]'::jsonb)
    into n, s, nms from public.property_documents d where d.property_id = p_id and d.kind is distinct from 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'documents', 'n', n, 'text', n || case when n = 1 then ' document you filed' else ' documents you filed' end, 'short', n || case when n = 1 then ' document' else ' documents' end, 'names', nms); end if;
  ids := ids || '|d' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id)
    into n, s from public.property_documents d where d.property_id = p_id and d.kind = 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'photos', 'n', n, 'text', n || case when n = 1 then ' photo' else ' photos' end); end if; ids := ids || '|f' || coalesce(s, '');
  -- the people named on it, with the email each could open it with, and what is recorded about the home
  select count(*), string_agg(md5(concat_ws('~', y.id, y.role, y.legal_name, y.pref_name, y.email, y.phone)), ',' order by y.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), 'No name') || case when btrim(y.email) <> '' then ' (' || btrim(y.email) || ')' else '' end, 160) order by y.position, y.id), '[]'::jsonb)
    into n, s, nms from public.property_people y where y.property_id = p_id and y.role <> 'former';
  if n > 0 then o := o || jsonb_build_object('key', 'people', 'n', n, 'text', n || case when n = 1 then ' person named on it' else ' people named on it' end, 'short', n || case when n = 1 then ' person' else ' people' end, 'names', nms); end if;
  ids := ids || '|n' || coalesce(s, '');
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.qa_answers y where y.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'answers', 'n', n, 'text', n || case when n = 1 then ' answer you filled in' else ' answers you filled in' end, 'short', n || case when n = 1 then ' answer' else ' answers' end); end if;
  ids := ids || '|q' || coalesce(s, '');
  select * into p from public.properties where id = p_id;
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.property_fact_values y where y.property_id = p_id;
  if n > 0 or p.description <> '{}'::jsonb or p.found <> '{}'::jsonb or p.disclosures <> '{}'::jsonb or p.ownership <> '{}'::jsonb or btrim(concat_ws('', p.title_ref, p.legal_description, p.owners_on_title)) <> '' then
    o := o || jsonb_build_object('key', 'facts', 'n', 1, 'text', 'What is recorded about the home', 'short', 'facts about the home'); end if;
  ids := ids || '|h' || md5(concat_ws('~', s, p.description, p.found, p.disclosures, p.ownership, p.title_ref, p.legal_description, p.owners_on_title)) || '|l' || coalesce((select string_agg(l.id::text || l.status, ',' order by l.id) from public.leads l where l.property_id = p_id), '');
  -- what stays: touches are never on the list (Tim's diary rule), and a goal keeps its own page
  select count(distinct x.communication_id) into k from public.crm_communication_links x where x.property_id = p_id or x.lead_id in (select l.id from public.leads l where l.property_id = p_id);
  select count(*) into g from public.leads l where l.property_id = p_id and l.status = 'open';
  select count(*) into n from public.area_reports r where r.property_id = p_id and r.status in ('ready', 'sent');   -- 086: made already, with a link that opens
  return jsonb_build_object('goes', o, 'touches', k, 'goals', g, 'reports', n, 'seen', md5(ids));
end $$;
revoke all on function public.property_goes_with(uuid) from public, anon, authenticated;

create or replace function public.agent_property_removable(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare why text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if public.property_is_removed(p_id) then return jsonb_build_object('ok', false, 'removed', true, 'why', 'This file is in Removed'); end if;
  why := public.property_remove_block(p_id);
  return jsonb_build_object('ok', why = '', 'removed', false, 'why', why)
    || case when why = '' then public.property_goes_with(p_id) else '{}'::jsonb end;   -- 096
end $$;
revoke all on function public.agent_property_removable(uuid) from public, anon;
grant execute on function public.agent_property_removable(uuid) to authenticated;

create or replace function public.agent_property_shelve(p_id uuid, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.properties; s public.record_shelf; me text := coalesce(auth.jwt()->>'email', ''); why text; addr text; other text; n integer := 0; went jsonb;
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
    went := public.property_goes_with(p_id)->'goes';   -- 096: said again in Removed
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
      values ('property', p_id, 'removed', me, left(coalesce(nullif(btrim(p.address), ''), 'No address yet'), 400), jsonb_build_object('address', p.address, 'went', went));   -- 096: went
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

create function public.agent_property_remove(p_id uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare w jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('shelf:property:' || coalesce(p_id::text, '')));
  perform 1 from public.properties where id = p_id for update;   -- anything being added to the file finishes first, and is then counted
  if not found then raise exception 'Property not found'; end if;
  if public.property_is_removed(p_id) then return jsonb_build_object('id', p_id, 'state', 'removed'); end if;
  w := public.agent_property_removable(p_id);
  if w->>'ok' is distinct from 'true' or w->>'seen' is distinct from p_seen then return jsonb_build_object('id', p_id, 'state', 'changed', 'now', w); end if;
  return public.agent_property_shelve(p_id, 'remove');
end $$;
revoke all on function public.agent_property_remove(uuid, text) from public, anon;
grant execute on function public.agent_property_remove(uuid, text) to authenticated;

-- a file in Removed: its documents and photos are off every page too (they are all there, and come back with it)
create policy pd_agent_not_removed on public.property_documents as restrictive for select to authenticated
  using (property_id is null or not public.is_agent() or not public.property_is_removed(property_id));
