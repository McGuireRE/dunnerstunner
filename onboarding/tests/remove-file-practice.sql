set local statement_timeout = '20s';
-- Rollback test for migration 096 (removing a property file that has guff on it). Built by tests/data-care-2-rollback.js 096, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. The output is
-- one line: "all N checks passed" or "PROBLEMS: ...". Invented data only: streets "Rbrf ...", emails at example.com, numbers 021 000 0xxx.
-- Of the rows already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; k int; b bigint; b2 bigint; r record; u uuid; it text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-rf-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000e2","email":"rb-rf-owner@example.com","role":"authenticated"}';
  p1 uuid; p2 uuid; p3 uuid; v1 uuid := gen_random_uuid(); a1 uuid; a2 uuid; d1 uuid; d2 uuid; c1 uuid; m1 uuid; m2 uuid; g1 uuid; tl uuid; s1 uuid;
  tags0 bigint; tagsum text; was0 jsonb; guards text; blocked0 jsonb;
begin
  perform set_config('lock_timeout', '5s', true);
  insert into public.agents (email, name) values ('rb-rf-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  -- what the files already there say today: 096 may only ever let more of them go, never fewer, and only for a document or history line
  select jsonb_object_agg(p.id::text, public.property_remove_block(p.id)) into blocked0 from public.properties p;
  select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) into guards from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal;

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

-- a buyer plan (085) with something in it: one that was only opened, or emptied again, is not counted
create function public.buyer_plan_there(p_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.buyer_plans b where b.property_id = p_id and (btrim(concat(b.summary, b.headline, b.ad_line, b.vision, b.private_note)) <> '' or jsonb_array_length(b.shots || b.tips || b.targets || b.spaces) > 0))
      or exists (select 1 from public.buyer_profiles b where b.property_id = p_id and b.removed_at is null)
$$;
revoke all on function public.buyer_plan_there(uuid) from public, anon, authenticated;

-- What goes with a file: [{key, n, text, short, names}], what stays (touches, goals), and seen: a mark of exactly which records that was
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
  n := n + 1; if not coalesce(((select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal) = guards), false) then bad := bad || 'a guard changed; '; end if;
  select count(*) into k from public.properties p where coalesce(blocked0->>p.id::text, '') = '' and public.property_remove_block(p.id) <> ''
     and not exists (select 1 from public.property_documents d where d.property_id = p.id) and not exists (select 1 from public.property_timelines t join public.timeline_comments c on c.timeline_id = t.id where t.property_id = p.id);
  n := n + 1; if not coalesce((k = 0), false) then bad := bad || 'a file that could be removed now cannot; '; end if;
  select count(*) into k from public.properties p where coalesce(blocked0->>p.id::text, '') <> '' and public.property_remove_block(p.id) = '' and blocked0->>p.id::text !~ '^(A document is filed|This file has a recorded history)';
  n := n + 1; if not coalesce((k = 0), false) then bad := bad || 'a file kept for something formal can now be removed; '; end if;

  -- ═══ a file with only his own guff: a First visit, a draft appraisal, a document he filed, six photos, notes of calls ═══
  insert into public.properties (address) values ('14 Rbrf Street, Rbton') returning id into p1;
  insert into public.crm_contacts (display_name, legal_name) values ('Robin Rbrf', 'Robin Rbrf') returning id into c1;
  insert into public.first_visits (id, property_id, started_from, created_by) values (v1, p1, 'address', 'rb-rf-agent@example.com');
  insert into public.property_rooms (id, property_id, first_visit_id, base, label) values (gen_random_uuid(), p1, v1, 'kitchen', 'Kitchen');
  insert into public.appraisal_views (property_id, address, title) values (p1, '14 Rbrf Street, Rbton', 'RB draft') returning id into a1;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
    (p1, 'Record of title', 'rb-title.pdf', 'properties/' || p1 || '/docs/rb-title.pdf', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'application/pdf') returning id into d1;
  for k in 1..6 loop
    insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
      (p1, 'Photo', 'rb' || k || '.jpg', 'properties/' || p1 || '/photos/rb' || k || '.jpg', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'image/jpeg') returning id into d2;
  end loop;
  insert into public.property_events (property_id, actor, kind) values (p1, 'rb-rf-agent@example.com', 'filed_as_different');
  insert into public.property_events (property_id, actor, kind) values (p1, 'rb-rf-agent@example.com', 'timeline_stage');
  insert into public.crm_property_links (contact_id, property_id, role) values (c1, p1, 'owner');
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '14 Rbrf Street', p1, c1) returning id into g1;
  insert into public.crm_communications (channel, summary) values ('call', 'RB rang about the garden') returning id into m1;
  insert into public.crm_communication_links (communication_id, contact_id, property_id, role) values (m1, c1, p1, 'about');
  insert into public.crm_communications (channel, summary) values ('meeting', 'RB called round') returning id into m2;
  insert into public.crm_communication_links (communication_id, lead_id, contact_id, role) values (m2, g1, c1, 'about');
  select count(*), md5(string_agg(to_jsonb(l)::text, '|' order by l.id)) into tags0, tagsum from public.crm_communication_links l;
  select to_jsonb(p) - 'updated_at' into was0 from public.properties p where p.id = p1;

  j := public.agent_property_removable(p1);
  n := n + 1; if not coalesce((j->>'ok' = 'true' and j->>'why' = ''), false) then bad := bad || 'a file with only his own things can be removed; '; end if;
  n := n + 1; if not coalesce(((select string_agg(e->>'text', '|') from jsonb_array_elements(j->'goes') e) = '1 First visit|1 draft appraisal|1 document you filed|6 photos'), false) then bad := bad || 'the list counts and names what goes; '; end if;
  n := n + 1; if not coalesce(((select e->'names' from jsonb_array_elements(j->'goes') e where e->>'key' = 'documents') = '["Record of title"]'::jsonb), false) then bad := bad || 'the document is named; '; end if;
  n := n + 1; if not coalesce(((j->>'touches')::int = 2 and (j->>'goals')::int = 1), false) then bad := bad || 'the notes of calls and visits and the goal are told as staying; '; end if;
  n := n + 1; if not coalesce((not exists (select 1 from jsonb_array_elements(j->'goes') e where e->>'key' not in ('visits', 'rooms', 'appraisals', 'agreements', 'appointments', 'checks', 'steps', 'documents', 'photos'))), false) then bad := bad || 'nothing else is on the list; '; end if;

  -- a person named on it, a fact, or a goal added since: each is on the list or in the mark, and an old list removes nothing
  begin
    insert into public.property_people (property_id, position, legal_name, email) values (p1, 1, 'Pat Rbrf', 'rb-rf-pat@example.com');
    j2 := public.agent_property_remove(p1, j->>'seen'); it := (j2->>'state') || '|' || coalesce((select (e->>'text') || (e->'names')::text from jsonb_array_elements(j2->'now'->'goes') e where e->>'key' = 'people'), '');
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((it = 'changed|1 person named on it["Pat Rbrf (rb-rf-pat@example.com)"]'), false) then bad := bad || 'a person on the file is told, with the email that opens it: ' || coalesce((it)::text, '') || '; '; end if;
  begin
    update public.properties set title_ref = 'RB1/1' where id = p1;
    j2 := public.agent_property_remove(p1, j->>'seen'); it := (j2->>'state') || '|' || (j2->'now'->'goes' @> '[{"key": "facts"}]'::jsonb)::text;
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((it = 'changed|true'), false) then bad := bad || 'and what is recorded about the home: ' || coalesce((it)::text, '') || '; '; end if;
  begin
    insert into public.leads (kind, place, property_id) values ('seller', '14 Rbrf Street', p1);
    it := public.agent_property_remove(p1, j->>'seen')->>'state';
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((it = 'changed'), false) then bad := bad || 'and a goal: ' || coalesce((it)::text, '') || '; '; end if;
  -- a formal paper by its name, whoever filed it
  foreach it in array array['Written appraisal given to owner', 'Authority to list', 'S&P', 'CDD form', 'trust_deed', 'deed of family trust', 'cdd_form', 'S and P', 'Listing authority'] loop
    begin
      update public.property_documents set title = it where id = d1; x := public.property_doc_block(d1);
      raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
    n := n + 1; if not coalesce((x like '%is a formal paper'), false) then bad := bad || 'a formal paper by its name: ' || coalesce((it)::text, '') || '; '; end if;
  end loop;
  begin
    update public.property_documents set title = 'Cross lease plan' where id = d1; x := public.property_doc_block(d1);
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  n := n + 1; if not coalesce((x = ''), false) then bad := bad || 'a cross lease plan is an ordinary title paper: ' || coalesce((x)::text, '') || '; '; end if;
  -- something is added between looking and tapping: refused, nothing changes, the list comes back
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
    (p1, 'LIM report', 'rb-lim.pdf', 'properties/' || p1 || '/docs/rb-lim.pdf', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'application/pdf') returning id into d2;
  j2 := public.agent_property_remove(p1, j->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'changed' and not public.property_is_removed(p1)), false) then bad := bad || 'a tap on an old list removes nothing; '; end if;
  n := n + 1; if not coalesce(((select e->>'text' from jsonb_array_elements(j2->'now'->'goes') e where e->>'key' = 'documents') = '2 documents you filed'), false) then bad := bad || 'and the new list comes back; '; end if;
  j2 := public.agent_property_remove(p1, null);
  n := n + 1; if not coalesce((j2->>'state' = 'changed'), false) then bad := bad || 'no list looked at, nothing removed; '; end if;
  j2 := public.agent_property_remove(p1, public.agent_property_removable(p1)->>'seen');
  n := n + 1; if not coalesce((j2->>'state' = 'removed' and public.property_is_removed(p1)), false) then bad := bad || 'the tap on the list as it is removes it; '; end if;
  select s.* into r from public.record_shelf s where s.kind = 'property' and s.record_id = p1;
  n := n + 1; if not coalesce(((select string_agg(coalesce(e->>'short', e->>'text'), ', ') from jsonb_array_elements(r.kept->'went') e) = '1 First visit, 1 draft appraisal, 2 documents, 6 photos'), false) then bad := bad || 'Removed can say what went with it; '; end if;
  j2 := public.agent_property_remove(p1, 'x');
  n := n + 1; if not coalesce((j2->>'state' = 'removed'), false) then bad := bad || 'a second tap says it is removed already; '; end if;

  -- Tim's diary rule: no touch and no tag is lost, or changed
  n := n + 1; if not coalesce(((select count(*) from public.crm_communication_links) = tags0 and (select md5(string_agg(to_jsonb(l)::text, '|' order by l.id)) from public.crm_communication_links l) = tagsum), false) then bad := bad || 'every tag on a call or visit is exactly as it was; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.crm_communications where id in (m1, m2)) = 2), false) then bad := bad || 'the calls and visits are kept; '; end if;
  n := n + 1; if not coalesce(((select l.status from public.leads l where l.id = g1) = 'open'), false) then bad := bad || 'the goal stays open; '; end if;

  -- while it is in Removed its documents and photos are read nowhere, and nothing of it was wiped
  set local role authenticated;
  select count(*) into k from public.property_documents where property_id = p1;
  reset role;
  n := n + 1; if not coalesce((k = 0), false) then bad := bad || 'Tim''s own pages read none of a removed file''s documents and photos; '; end if;
  n := n + 1; if not coalesce(((select count(*) from public.property_documents where property_id = p1) = 8 and exists (select 1 from public.first_visits where id = v1) and exists (select 1 from public.appraisal_views where id = a1)), false) then bad := bad || 'nothing was wiped; '; end if;
  perform public.agent_property_shelve(p1, 'restore');
  set local role authenticated;
  select count(*) into k from public.property_documents where property_id = p1;
  reset role;
  n := n + 1; if not coalesce((k = 8 and not public.property_is_removed(p1)), false) then bad := bad || 'brought back whole: the documents and photos; '; end if;
  n := n + 1; if not coalesce(((select to_jsonb(p) - 'updated_at' from public.properties p where p.id = p1) = was0), false) then bad := bad || 'and the file itself, word for word; '; end if;
  n := n + 1; if not coalesce((not exists (select 1 from public.record_shelf where record_id in (p1, a1))), false) then bad := bad || 'and its draft appraisal; '; end if;

  -- ═══ what still keeps a file ═══
  -- a document: shared once (and unshared since), made by the system, formal, or by someone who can't be told
  update public.property_documents set shared_at = now() where id = d2;
  n := n + 1; if not coalesce((public.property_remove_block(p1) = '"LIM report" has been shared with the owner, so this file can''t be removed'), false) then bad := bad || 'a shared document keeps the file, and is named; '; end if;
  update public.property_documents set shared_at = null where id = d2;
  n := n + 1; if not coalesce((public.property_remove_block(p1) like '"LIM report" has been shared%'), false) then bad := bad || 'shared once and unshared since still keeps it; '; end if;
  insert into public.properties (address) values ('15 Rbrf Street, Rbton') returning id into p2;
  foreach x in array array['generated|system|Other|rb.pdf|came from a signing', 'uploaded|agent|Other|rb.pdf|can''t be told who filed', 'uploaded||Photo|rb.jpg|can''t be told who filed', 'uploaded|rb-rf-owner@example.com|Other|rb.pdf|can''t be told who filed',
      'uploaded|rb-rf-agent@example.com|Sale and purchase agreement|rb.pdf|is a formal paper', 'uploaded|rb-rf-agent@example.com|Identity document|rb.pdf|is a formal paper', 'dropped|rb-rf-agent@example.com|Signed listing form|rb.pdf|is a formal paper',
      'dropped|rb-rf-agent@example.com||Smith passport.pdf|is a formal paper'] loop
    begin
      insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
        (p2, nullif(split_part(x, '|', 3), ''), split_part(x, '|', 4), 'properties/' || p2 || '/docs/x' || md5(x) || '.pdf', case when split_part(x, '|', 1) = 'uploaded' then 'property-files' else 'private' end,
         split_part(x, '|', 1), nullif(split_part(x, '|', 2), ''), 'application/pdf');
      it := public.property_remove_block(p2);
      raise exception 'undo_one';
    exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
    n := n + 1; if not coalesce((position(split_part(x, '|', 5) in it) > 0 and it like '%, so this file can''t be removed'), false) then bad := bad || 'a document that must keep the file did not; '; end if;
  end loop;
  -- a document the page says is Tim's, filed under another sign-in: the history line tells, and it keeps the file
  perform set_config('request.jwt.claims', other, true);
  insert into public.property_documents (property_id, kind, name, path, source, created_by) values (p2, 'Rates notice', 'rb.pdf', 'agreements/x/rb.pdf', 'dropped', 'rb-rf-agent@example.com') returning id into d2;
  perform set_config('request.jwt.claims', agent, true);
  n := n + 1; if not coalesce((public.property_doc_block(d2) like 'It can''t be told who filed%'), false) then bad := bad || 'the history line has the last word on who filed it; '; end if;
  -- what was in Tim's own drop box, read by the reader, is his own
  insert into public.properties (address) values ('16 Rbrf Street, Rbton') returning id into p3;
  insert into public.property_documents (property_id, kind, name, path, source, created_by) values (p3, 'Past marketing proposal', 'rb.pdf', 'inbox/x/rb.pdf', 'dropped', 'rb-rf-agent@example.com') returning id into d2;
  n := n + 1; if not coalesce((public.property_remove_block(p3) = ''), false) then bad := bad || 'a paper he dropped in to be read goes with the file; '; end if;
  -- removed from the file already, but shared before that: still keeps it
  insert into public.property_document_events (property_id, document_id, actor, kind) values (p3, d2, 'rb-rf-agent@example.com', 'exported');
  n := n + 1; if not coalesce((public.property_remove_block(p3) like '%has been used or sent%'), false) then bad := bad || 'an export handed on keeps the file; '; end if;

  -- history: a kind not known today, or his own kind by someone else
  foreach x in array array['stage_changed|rb-rf-agent@example.com', 'something_new|rb-rf-agent@example.com', 'timeline_stage|rb-rf-owner@example.com', 'timeline_stage|system'] loop
    begin
      insert into public.property_events (property_id, actor, kind) values (p1, split_part(x, '|', 2), split_part(x, '|', 1));
      delete from public.property_documents where false;
      it := (select string_agg(e.kind, ',') from public.property_events e where e.property_id = p1);
      -- p1 also has the once-shared document, so ask on a clean file
      insert into public.properties (address) values ('17 Rbrf Street, Rbton') returning id into u;
      insert into public.property_events (property_id, actor, kind) values (u, split_part(x, '|', 2), split_part(x, '|', 1));
      it := public.property_remove_block(u);
      raise exception 'undo_one';
    exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
    n := n + 1; if not coalesce((it like 'This file has a recorded history%so this file can''t be removed'), false) then bad := bad || 'a history line that must keep the file did not; '; end if;
  end loop;

  -- signing, agreements, questions, sign-ins, appraisals, offers, checks, a client's words: each on its own clean file, each names the thing
  for x, it in select * from (values
      ('update public.properties set stage = ''live'' where id = $1', 'been through signing'),
      ('update public.properties set stage = ''withdrawn'' where id = $1', 'been through signing'),
      ('insert into public.agreements (property_id, address, status, sent_at) values ($1, ''RB'', ''sent'', ''2025-12-03 10:00+13'')', 'An agreement was sent for this file on 3 December 2025'),
      ('insert into public.prelistings (property_id, address, contact_email, status, invited_at) values ($1, ''RB'', ''rb-rf-owner@example.com'', ''appraisal'', now())', 'Questions before we meet were sent for this file on'),
      ('insert into public.property_people (property_id, legal_name, email, user_id) values ($1, ''RB Owner'', '''', (select id from auth.users limit 1))', 'sign-in'),
      ('insert into public.property_inspections (property_id, created_by, sent_at) values ($1, ''rb'', now())', 'A disclosures check went to the owners on'),
      ('insert into public.timeline_comments (timeline_id, from_email, words) select id, ''rb-rf-owner@example.com'', ''RB hello'' from public.property_timelines where property_id = $1', 'written on this file''s timeline'),
      ('insert into public.campaign_stats (property_id, period_start, period_end) values ($1, current_date, current_date)', 'Marketing has started'),
      ('insert into public.buyer_feedback (property_id, feedback) values ($1, ''RB liked it'')', 'Marketing has started')
    ) as t(st, words) loop
    begin
      insert into public.properties (address) values ('18 Rbrf Street, Rbton') returning id into u;
      if x like '%auth.users%' and not exists (select 1 from auth.users) then raise exception 'skip_one'; end if;
      execute x using u;
      j := public.agent_property_removable(u);
      raise exception 'undo_one';
    exception when others then if sqlerrm = 'skip_one' then continue; elsif sqlerrm <> 'undo_one' then j := jsonb_build_object('why', 'ERROR ' || sqlerrm); end if; end;
    n := n + 1; if not coalesce((j->>'ok' = 'false' and position(it in j->>'why') > 0 and j->>'why' ~ ', so (it|this file) can''t be removed$' and not j ? 'goes'), false) then bad := bad || 'something formal did not keep the file, or was not named; '; end if;
    if right(bad, 40) like '%was not named; ' then bad := bad || '[' || left(x, 60) || ' gave ' || coalesce(j->>'why', '') || '] '; end if;
  end loop;
  -- a sent appraisal is named with its day
  insert into public.appraisal_views (property_id, address, title) values (p3, '16 Rbrf Street, Rbton', 'RB sent') returning id into a2;
  begin
    perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
    it := public.property_remove_block(p3); raise exception 'undo_one';
  exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
  n := n + 1; if not coalesce((it like 'An appraisal was sent to the owner%so this file can''t be removed'), false) then bad := bad || 'a sent appraisal keeps the file; '; end if;

  -- ═══ a buyer plan (085) goes with its file, is counted, and a change to it is seen ═══
  insert into public.properties (address) values ('40 Rbrf Street, Rbton') returning id into p3;
  j2 := public.agent_buyers_save(p3, 0, gen_random_uuid(), '{"summary":"RB summary"}', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'RB family')));
  j := public.agent_property_removable(p3);
  n := n + 1; if not coalesce((j->>'ok' = 'true' and j->'goes' @> '[{"key":"buyers","n":1,"text":"1 buyer plan"}]'), false) then bad := bad || 'a buyer plan is not counted: ' || coalesce((j::text)::text, '') || '; '; end if;
  perform public.agent_buyers_save(p3, 1, gen_random_uuid(), '{"summary":"RB changed"}', '[]');
  n := n + 1; if not coalesce((public.agent_property_remove(p3, j->>'seen')->>'state' = 'changed'), false) then bad := bad || 'a buyer plan changed since he looked is not seen; '; end if;
  n := n + 1; if not coalesce((public.agent_property_remove(p3, public.agent_property_removable(p3)->>'seen')->>'state' = 'removed' and exists (select 1 from public.buyer_plans where property_id = p3)), false) then bad := bad || 'a file with a buyer plan is not removed, or its plan is lost; '; end if;
  n := n + 1; if not coalesce((j->>'reports' = '0'), false) then bad := bad || 'an area report is counted where there is none; '; end if;
  n := n + 1; begin perform public.agent_buyers_save(p3, 2, gen_random_uuid(), '{"summary":"RB late"}', '[]'); bad := bad || 'a buyer plan saved on a removed file: WAS ALLOWED; '; exception when others then if position('in Removed' in sqlerrm) = 0 then bad := bad || 'a buyer plan saved on a removed file: refused in other words (' || sqlerrm || '); '; end if; end;
  insert into public.properties (address) values ('41 Rbrf Street, Rbton') returning id into p2; perform public.agent_buyers_save(p2, 0, gen_random_uuid(), '{}', '[]');
  insert into public.area_reports (kind, own_listing, property_id, started_from, status, slug, token_hash) values ('seller', false, p2, 'property', 'ready', 'rbton', repeat('cd', 32));
  j := public.agent_property_removable(p2); n := n + 1; if not coalesce((not j->'goes' @> '[{"key":"buyers"}]' and j->>'reports' = '1'), false) then bad := bad || 'an empty buyer plan is counted, or an area report is not said: ' || coalesce((j::text)::text, '') || '; '; end if;
  perform public.agent_property_shelve(p3, 'restore'); n := n + 1; if not coalesce(((select summary from public.buyer_plans where property_id = p3) = 'RB changed'), false) then bad := bad || 'brought back, its buyer plan is not as it was; '; end if;

  -- ═══ who may call it ═══
  perform set_config('request.jwt.claims', other, true);
  n := n + 1; begin perform public.agent_property_removable(p1); bad := bad || 'a client asking what can be removed: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a client asking what can be removed: refused in other words (' || sqlerrm || '); '; end if; end;
  n := n + 1; begin perform public.agent_property_remove(p1, 'x'); bad := bad || 'a client removing a file: WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) = 0 then bad := bad || 'a client removing a file: refused in other words (' || sqlerrm || '); '; end if; end;
  perform set_config('request.jwt.claims', agent, true);
  foreach x in array array['shelf_day(timestamptz)', 'property_doc_block(uuid)', 'property_goes_with(uuid)', 'property_remove_block(uuid)', 'buyer_plan_there(uuid)'] loop
    n := n + 1; if not coalesce((not has_function_privilege('anon', ('public.' || x)::regprocedure, 'execute') and not has_function_privilege('authenticated', ('public.' || x)::regprocedure, 'execute')), false) then bad := bad || 'a helper can be called from outside; '; end if;
  end loop;
  foreach x in array array['agent_property_removable(uuid)', 'agent_property_remove(uuid, text)', 'agent_property_shelve(uuid, text)'] loop
    n := n + 1; if not coalesce((not has_function_privilege('anon', ('public.' || x)::regprocedure, 'execute') and has_function_privilege('authenticated', ('public.' || x)::regprocedure, 'execute')), false) then bad := bad || 'the grants on a function are wrong; '; end if;
  end loop;

  if bad = '' then raise exception 'ROLLBACK all % checks passed', n; else raise exception 'ROLLBACK PROBLEMS (of % checks): %', n, bad; end if;
end $t$;
