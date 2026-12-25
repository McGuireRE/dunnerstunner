-- 083: "Same person" never loses a no (found in review, 25 December 2026). Number provisional. Written and tested on the local stand-in only
-- (tests/same-person-no-rollback.js, tests/same-person-no-race.js); NOT applied.
--
-- The fault: agent_person_link_resolve joins a newer record to the one Tim already had, then archives the newer one, and a no to emails
-- on it was lost: their answer (marketing_consent opted_out), do not contact (status), and an opt-out on an address or number the kept
-- record has too (the copy says "on conflict do nothing"). The kept record could go on saying Yes.
--
-- New, internal (nobody may call it): person_carry_no(newer, kept). Replaced from its LIVE text (read 25 December 2026, md5 of
-- pg_get_functiondef below), only the lines marked 083 added; same signature, security, search_path and grants: agent_person_link_resolve.
-- When the join archives the newer record, an open question that named it names the kept one (a no said later in a chain was put on the
-- archived one, found in review 2); one the kept record itself had about it is answered (one that asks him to split a name stays). When the newer one stays, its questions are left alone.
-- Nothing stored changes, nothing is sent, and no trigger, guard or policy on signed records is touched.
--
-- The rules: a no always wins over a yes; a yes is never carried. It runs for every question's source, on every "Same person", also when
-- the newer record is not archived because something else still names it: they are one person, so their no holds on the record he keeps.
-- Locks (as 072): the questions naming the newer record, then both records, are taken without waiting (8 tries each, about 2.4 s, then
-- "Busy, try again", nothing kept). They come after everything in the function that can wait, so holding them can't make a deadlock. Two leads
-- that ask about each other, tapped at once, deadlocked in lead_person_join before 083: for that pair both records are taken first (waited for, as lead_person_join does).
-- Undo: onboarding/migrations/000_schema_reference.md, section 083.

do $guard$
begin
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.agent_person_link_resolve(uuid,boolean)')) is distinct from '70b29adf85abc6e517bb1e750478bc95' then
    raise exception 'STOPPED: agent_person_link_resolve is not the function 083 was written from. Read it again and put 083''s marked lines into it';
  end if;
  if to_regprocedure('public.contact_take(uuid,boolean,uuid[],uuid[],text,uuid[],uuid[])') is null or to_regprocedure('public.contact_change_put(uuid,text,uuid,text,jsonb,jsonb,jsonb,uuid)') is null then
    raise exception 'STOPPED: contact_take or contact_change_put (072) is not here';
  end if;
end $guard$;

-- the newer record's no, put on the kept one before the newer one is archived (which overwrites its do not contact). True when it turned
-- their yes to emails into a no. The resolve has already copied the ways to reach them that the kept record hadn't
create function public.person_carry_no(p_dup uuid, p_target uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts; c public.crm_contacts; em public.crm_contact_methods; how text; ts timestamptz;
begin
  if p_dup is null or p_target is null or p_dup = p_target then return false; end if;
  -- both, before either is read: a no being saved on the newer one at this moment is waited for, never missed. The newer one with its
  -- files and homes (true), so the archive that follows has nothing left to wait for
  perform public.contact_take(p_dup, true);
  perform public.contact_take(p_target, false);
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null then return false; end if;
  -- an address or number both have (a mobile may be saved as a phone): opted out on the newer one is opted out here
  update public.crm_contact_methods m set opted_out_at = q.at
    from (select x.kind, x.value_norm, min(x.opted_out_at) as at from public.crm_contact_methods x where x.contact_id = d.id and x.opted_out_at is not null and x.value_norm <> '' group by x.kind, x.value_norm) q
   where m.contact_id = t.id and m.opted_out_at is null and m.value_norm = q.value_norm and (m.kind = q.kind or (m.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone')));
  update public.crm_contacts set status = 'do_not_contact' where id = t.id and d.status = 'do_not_contact' and status in ('active', 'inactive');
  -- their answer to emails: the newer one's own no; or a yes here beside do not contact or an email address opted out there; or do not
  -- contact where this record's status can't hold it (archived or deceased, which stay as they are). A no to a number alone leaves a yes to emails
  if t.marketing_consent = 'opted_out' then return false; end if;
  select * into em from public.crm_contact_methods x where x.contact_id = d.id and x.kind = 'email' and x.opted_out_at is not null order by x.opted_out_at limit 1;
  if d.marketing_consent = 'opted_out' then how := nullif(btrim(d.consent_source), ''); ts := d.consent_at;
  elsif (t.marketing_consent = 'opted_in' and (em.id is not null or d.status = 'do_not_contact')) or (d.status = 'do_not_contact' and t.status not in ('active', 'inactive', 'do_not_contact')) then
    how := 'From the record joined on ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || ': ' || case when em.id is not null then 'no to emails at ' || em.value else 'do not contact' end;
    ts := em.opted_out_at;
  else return false; end if;
  -- the same columns, and the same line in their history with its Undo, as Tim's own tap (agent_contact_save, which refuses someone archived)
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = left(how, 200), consent_at = coalesce(ts, now()) where id = t.id returning * into c;
  perform public.contact_change_put(t.id, 'consent', null, 'Emails from you: ' || case t.marketing_consent when 'opted_in' then 'Yes' else 'Not asked' end || ' to No' || coalesce(', ' || c.consent_source, '') || ', ' || public.contact_day((c.consent_at at time zone 'Pacific/Auckland')::date),
    jsonb_build_object('state', t.marketing_consent, 'how', t.consent_source, 'at', t.consent_at), jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at));
  return t.marketing_consent = 'opted_in';
end $$;
revoke all on function public.person_carry_no(uuid, uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.person_links; target uuid;
  no boolean := false;   -- 083
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
    if l.source in ('lead', 'lead_person') and exists (select 1 from public.person_links x where x.contact_id = target and x.doubt_contact_id = l.contact_id and x.doubt is not null) then perform 1 from public.crm_contacts where id in (l.contact_id, target) order by id for update; end if;   -- 083: each asks about the other: both records first, held as lead_person_join holds them, or two taps at once deadlock there
    update public.person_links set contact_id = target, matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
    insert into public.crm_contact_methods (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
      select target, m.kind, m.label, m.value, m.value_norm, false, m.opted_out_at, m.bounced_at, m.source, m.got, m.found_where, m.found_on from public.crm_contact_methods m where m.contact_id = l.contact_id
      on conflict (contact_id, kind, value_norm) do nothing;
    if l.source = 'property_people' then update public.property_people set contact_id = target where id = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'agreement_people' then update public.agreement_people set contact_id = target where id = l.source_id and signed_at is null and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_listing' then update public.ql_listings set vendor_contact_id = target where id = l.source_id and vendor_contact_id is not distinct from l.contact_id;
    elsif l.source = 'prelisting' then update public.qa_answers set contact_id = target where source = 'questionnaire' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_seller_lead' then update public.qa_answers set contact_id = target where source = 'quiet_list_seller_form' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source in ('lead', 'lead_person') then perform public.lead_person_join(case when l.source = 'lead' then l.source_id else (select x.lead_id from public.lead_people x where x.id = l.source_id) end, l.contact_id, target);   -- 061
    end if;
    if l.property_id is not null and l.role is not null then
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, source) values (target, l.property_id, l.role, true, current_date, l.source)
      on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null;
      if not exists (select 1 from public.person_links x where x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = l.role) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id and property_id = l.property_id and role = l.role;
      end if;
    end if;
    for i in 1 .. 8 loop   -- 083: any other question naming the newer record, taken without waiting (as contact_take) before the two records are: another tap on one of them ends first, or this one says Busy
      begin perform 1 from public.person_links where doubt_contact_id = l.contact_id and doubt is not null order by id for update nowait; exit;   -- 083
      exception when lock_not_available then if i = 8 then raise exception 'Busy, try again'; end if; end;   -- 083
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));   -- 083
    end loop;   -- 083
    no := public.person_carry_no(l.contact_id, target);   -- 083: a no to emails comes across first, whether or not the newer one is then archived
    if not exists (select 1 from public.person_links where contact_id = l.contact_id) and not exists (select 1 from public.aml_files where contact_id = l.contact_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id;
      update public.crm_contacts set archived_at = now(), status = 'archived', notes = concat_ws(E'\n', notes, 'Joined to another record by Tim on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')) where id = l.contact_id;
      update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target and doubt not like 'This name looks like more than one person%';   -- 083: the kept one's own question about the record now archived is the same pair, so it is answered
      update public.person_links set doubt_contact_id = null, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target;   -- 083: but one that asks him to split a name stays, asking about nobody else
      update public.person_links set doubt_contact_id = target, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null;   -- 083: any other question about it asks about the kept one, so a later no lands there
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  if no then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', jsonb_build_object('emails_no', true)); end if;   -- 083: their yes became a no, so he is told
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $function$;
-- (agent_person_link_resolve keeps its own grants: create or replace leaves them as they are)
