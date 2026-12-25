-- Rollback test for migration 083 ("Same person" never loses a no). Run with onboarding/tests/same-person-no-rollback.js, which puts the
-- whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong; the first line counts them. It writes invented rows of its own only
-- (names Rnsomething, rn...@example.test, numbers 021 000 09xx, "n Rnjoin Street, Rnvale"). Nothing is sent. It prints labels only.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; r jsonb; src text; f text; n int := 0; a uuid; b uuid; lk uuid; lk2 uuid; pid uuid; pid2 uuid; ch uuid; row1 uuid;
  c uuid; d uuid; e uuid; lk3 uuid; row2 uuid; row0 jsonb; row3 jsonb;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rn-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  fns_before text; trg_before text; pol_before text; con_before text; link_before text; met_before text; chg_before text; acl_before text; def_before text;
begin
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is not null then raise exception 'STOPPED: 083 is already applied here'; end if;
  def_before := pg_get_functiondef('public.agent_person_link_resolve(uuid,boolean)'::regprocedure);
  select p.proacl::text into acl_before from pg_proc p where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure;
  select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_person_link_resolve', 'person_carry_no');
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into con_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into link_before from public.person_links q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into met_before from public.crm_contact_methods q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into chg_before from public.crm_contact_changes q;

  execute $mig$do $guard$
begin
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.agent_person_link_resolve(uuid,boolean)')) is distinct from '70b29adf85abc6e517bb1e750478bc95' then
    raise exception 'STOPPED: agent_person_link_resolve is not the function 083 was written from. Read it again and put 083''s marked lines into it';
  end if;
  if to_regprocedure('public.contact_take(uuid,boolean,uuid[],uuid[],text,uuid[],uuid[])') is null or to_regprocedure('public.contact_change_put(uuid,text,uuid,text,jsonb,jsonb,jsonb,uuid)') is null then
    raise exception 'STOPPED: contact_take or contact_change_put (072) is not here';
  end if;
end $guard$;

create function public.person_carry_no(p_dup uuid, p_target uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts; c public.crm_contacts; em public.crm_contact_methods; how text; ts timestamptz;
begin
  if p_dup is null or p_target is null or p_dup = p_target then return false; end if;
  perform public.contact_take(p_dup, true);
  perform public.contact_take(p_target, false);
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null then return false; end if;
  update public.crm_contact_methods m set opted_out_at = q.at
    from (select x.kind, x.value_norm, min(x.opted_out_at) as at from public.crm_contact_methods x where x.contact_id = d.id and x.opted_out_at is not null and x.value_norm <> '' group by x.kind, x.value_norm) q
   where m.contact_id = t.id and m.opted_out_at is null and m.value_norm = q.value_norm and (m.kind = q.kind or (m.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone')));
  update public.crm_contacts set status = 'do_not_contact' where id = t.id and d.status = 'do_not_contact' and status in ('active', 'inactive');
  if t.marketing_consent = 'opted_out' then return false; end if;
  select * into em from public.crm_contact_methods x where x.contact_id = d.id and x.kind = 'email' and x.opted_out_at is not null order by x.opted_out_at limit 1;
  if d.marketing_consent = 'opted_out' then how := nullif(btrim(d.consent_source), ''); ts := d.consent_at;
  elsif (t.marketing_consent = 'opted_in' and (em.id is not null or d.status = 'do_not_contact')) or (d.status = 'do_not_contact' and t.status not in ('active', 'inactive', 'do_not_contact')) then
    how := 'From the record joined on ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || ': ' || case when em.id is not null then 'no to emails at ' || em.value else 'do not contact' end;
    ts := em.opted_out_at;
  else return false; end if;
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
end $function$;$mig$;

  -- ── applying it changes nothing stored, and no other function, trigger or policy ──
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contacts q) = con_before and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.person_links q) = link_before
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contact_methods q) = met_before and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contact_changes q) = chg_before), false) then out := out || 'nothing stored changed; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING STORED CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_person_link_resolve', 'person_carry_no')) = fns_before
    and (select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal) = trg_before
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before), false) then out := out || 'no other function, no trigger and no policy changed; '; good := good + 1; else bad := bad + 1; out := out || 'NO OTHER FUNCTION, NO TRIGGER AND NO POLICY CHANGED IS WRONG; '; end if;
  if coalesce(((select string_agg(x, E'\n' order by i) from regexp_split_to_table(pg_get_functiondef('public.agent_person_link_resolve(uuid,boolean)'::regprocedure), E'\n') with ordinality q(x, i) where x !~ '-- 083') = def_before), false) then out := out || 'the join is as it was, but for lines marked 083; '; good := good + 1; else bad := bad + 1; out := out || 'THE JOIN IS AS IT WAS, BUT FOR LINES MARKED 083 IS WRONG; '; end if;
  if coalesce(((select p.proacl::text from pg_proc p where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure) = acl_before), false) then out := out || 'the join keeps its grants; '; good := good + 1; else bad := bad + 1; out := out || 'THE JOIN KEEPS ITS GRANTS IS WRONG; '; end if;
  if coalesce(((select p.prosecdef and p.proconfig @> array['search_path=public'] and not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and coalesce(p.proacl::text, '') !~ '[{,]=X' from pg_proc p where p.oid = to_regprocedure('public.person_carry_no(uuid,uuid)'))), false) then out := out || 'the helper is closed to everyone; '; good := good + 1; else bad := bad + 1; out := out || 'THE HELPER IS CLOSED TO EVERYONE IS WRONG; '; end if;

  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_person_link_resolve(gen_random_uuid(), true); bad := bad + 1; out := out || 'A STRANGER JOINING WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger joining: refused; '; good := good + 1; else bad := bad + 1; out := out || 'A STRANGER JOINING FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- ── every place a question comes from, each way to say no: the kept record's yes becomes a no, and Tim is told ──
  foreach src in array array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person'] loop
    foreach f in array array['said no', 'an address both have', 'an address only the newer has', 'do not contact'] loop
      n := n + 1;
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source, consent_at) values ('person', 'Rnkept ' || n, 'other', 'opted_in', 'Rn asked for them', now() - interval '9 days') returning id into a;
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source, consent_at, status) values ('person', 'Rnnew ' || n, 'other', case when f = 'said no' then 'opted_out' else 'unknown' end, case when f = 'said no' then 'Rn told you no' end,
        case when f = 'said no' then now() - interval '3 days' end, case when f = 'do not contact' then 'do_not_contact' else 'active' end) returning id into b;
      insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (a, 'email', 'rnkept' || n || '@example.test', true, 'tim');
      insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, opted_out_at) values (b, 'email', case when f = 'an address only the newer has' then 'rnnew' else 'rnkept' end || n || '@example.test', true, 'tim', case when f like 'an address%' then now() - interval '3 days' end);
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, src, gen_random_uuid(), 'new', 'Same name as Rnkept', a) returning id into lk;
      j := public.agent_person_link_resolve(lk, true);
      if coalesce(((select marketing_consent = 'opted_out' and archived_at is null and status = case when f = 'do not contact' then 'do_not_contact' else 'active' end and (consent_at at time zone 'Pacific/Auckland')::date = ((case when f = 'do not contact' then now() else now() - interval '3 days' end) at time zone 'Pacific/Auckland')::date
          and consent_source like case f when 'said no' then 'Rn told you no' when 'do not contact' then 'From the record joined on %: do not contact' else 'From the record joined on %: no to emails at rn%@example.test' end from public.crm_contacts where id = a)
        and j->'said' = '{"emails_no":true}'::jsonb and (j->>'contact_id')::uuid = a and j->>'matched_by' = 'tim' and (select archived_at is not null and status = 'archived' from public.crm_contacts where id = b)
        and (f not like 'an address%' or (select count(*) = 1 from public.crm_contact_methods where contact_id = a and opted_out_at is not null))
        and (select count(*) = 1 and bool_and(label like 'Emails from you: Yes to No%') from public.crm_contact_changes where contact_id = a and what = 'consent')), false) then out := out || 'every source: the no comes across, he is told, and it is in their history; '; good := good + 1; else bad := bad + 1; out := out || 'EVERY SOURCE: THE NO COMES ACROSS, HE IS TOLD, AND IT IS IN THEIR HISTORY IS WRONG; '; end if;
    end loop;
  end loop;

  -- ── Undo on their page still works on the line it left ──
  select id into ch from public.crm_contact_changes where contact_id = a and what = 'consent'; if ch is not null then perform public.agent_person_change_undo(ch); end if;
  if coalesce((ch is not null and (select marketing_consent = 'opted_in' and consent_source = 'Rn asked for them' and consent_at = now() - interval '9 days' and status = 'do_not_contact' from public.crm_contacts where id = a)), false) then out := out || 'undo puts back what their record said before, with its date, and leaves do not contact; '; good := good + 1; else bad := bad + 1; out := out || 'UNDO PUTS BACK WHAT THEIR RECORD SAID BEFORE, WITH ITS DATE, AND LEAVES DO NOT CONTACT IS WRONG; '; end if;

  -- ── the rest of the rules, one pair each ──
  foreach f in array array['nothing said', 'number both have', 'a yes on the newer', 'their own no', 'never asked, a no', 'never asked, do not contact', 'kept archived, said no', 'kept archived, do not contact', 'kept deceased, do not contact', 'long words', 'someone else'] loop
    n := n + 1;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source, status, archived_at) values ('person', 'Rnkept ' || n, 'other', case when f in ('nothing said', 'number both have', 'kept archived, said no', 'long words', 'someone else') then 'opted_in' when f = 'their own no' then 'opted_out' else 'unknown' end,
      case when f = 'their own no' then 'Rn first no' end, case when f like 'kept archived%' then 'archived' when f like 'kept deceased%' then 'deceased' else 'active' end, case when f like 'kept archived%' then now() end) returning id into a;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source, status) values ('person', 'Rnnew ' || n, 'other', case when f = 'a yes on the newer' then 'opted_in' when f in ('their own no', 'never asked, a no', 'kept archived, said no', 'long words', 'someone else') then 'opted_out' else 'unknown' end,
      case when f = 'long words' then repeat('Rn ', 100) when f <> 'a yes on the newer' then 'Rn told you no' end, case when f like '%do not contact' then 'do_not_contact' else 'active' end) returning id into b;
    insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, opted_out_at) values (a, 'mobile', '021 000 09' || n, true, 'tim', null), (b, 'phone', '021 000 09' || n, true, 'tim', case when f = 'number both have' then now() - interval '3 days' end);
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rnkept', a) returning id into lk;
    j := public.agent_person_link_resolve(lk, f <> 'someone else');
    if f = 'nothing said' then if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_in' and status = 'active' from public.crm_contacts where id = a) and not exists (select 1 from public.crm_contact_changes where contact_id = a)), false) then out := out || 'nothing said: the same answer as before, and their yes stands; '; good := good + 1; else bad := bad + 1; out := out || 'NOTHING SAID: THE SAME ANSWER AS BEFORE, AND THEIR YES STANDS IS WRONG; '; end if;
    elsif f = 'number both have' then if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_in' from public.crm_contacts where id = a) and (select bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = a)), false) then out := out || 'a number both have, opted out: opted out here too, a mobile or a phone; their yes to emails stands; '; good := good + 1; else bad := bad + 1; out := out || 'A NUMBER BOTH HAVE, OPTED OUT: OPTED OUT HERE TOO, A MOBILE OR A PHONE; THEIR YES TO EMAILS STANDS IS WRONG; '; end if;
    elsif f = 'a yes on the newer' then if coalesce((not (j ? 'said') and (select marketing_consent = 'unknown' from public.crm_contacts where id = a)), false) then out := out || 'a yes is never carried; '; good := good + 1; else bad := bad + 1; out := out || 'A YES IS NEVER CARRIED IS WRONG; '; end if;
    elsif f = 'their own no' then if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_out' and consent_source = 'Rn first no' from public.crm_contacts where id = a)), false) then out := out || 'a no already there keeps its own words, and nothing is said; '; good := good + 1; else bad := bad + 1; out := out || 'A NO ALREADY THERE KEEPS ITS OWN WORDS, AND NOTHING IS SAID IS WRONG; '; end if;
    elsif f = 'never asked, a no' then if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_out' and consent_source = 'Rn told you no' from public.crm_contacts where id = a)), false) then out := out || 'never asked: the no comes across; no yes changed, so nothing is said; '; good := good + 1; else bad := bad + 1; out := out || 'NEVER ASKED: THE NO COMES ACROSS; NO YES CHANGED, SO NOTHING IS SAID IS WRONG; '; end if;
    elsif f = 'never asked, do not contact' then if coalesce((not (j ? 'said') and (select marketing_consent = 'unknown' and status = 'do_not_contact' from public.crm_contacts where id = a)), false) then out := out || 'never asked: do not contact comes across; '; good := good + 1; else bad := bad + 1; out := out || 'NEVER ASKED: DO NOT CONTACT COMES ACROSS IS WRONG; '; end if;
    elsif f = 'kept archived, said no' then if coalesce(((j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' and status = 'archived' and archived_at is not null from public.crm_contacts where id = a)), false) then out := out || 'an archived record keeps the no, and stays archived; '; good := good + 1; else bad := bad + 1; out := out || 'AN ARCHIVED RECORD KEEPS THE NO, AND STAYS ARCHIVED IS WRONG; '; end if;
    elsif f = 'kept archived, do not contact' then if coalesce(((select marketing_consent = 'opted_out' and consent_source like '%: do not contact' and status = 'archived' from public.crm_contacts where id = a)), false) then out := out || 'an archived record can''t hold do not contact, so its answer is no; '; good := good + 1; else bad := bad + 1; out := out || 'AN ARCHIVED RECORD CAN''T HOLD DO NOT CONTACT, SO ITS ANSWER IS NO IS WRONG; '; end if;
    elsif f = 'kept deceased, do not contact' then if coalesce(((select marketing_consent = 'opted_out' and status = 'deceased' from public.crm_contacts where id = a)), false) then out := out || 'deceased stays deceased, and its answer is no; '; good := good + 1; else bad := bad + 1; out := out || 'DECEASED STAYS DECEASED, AND ITS ANSWER IS NO IS WRONG; '; end if;
    elsif f = 'long words' then if coalesce(((select marketing_consent = 'opted_out' and length(consent_source) <= 200 from public.crm_contacts where id = a)), false) then out := out || 'very long words never stop the join; '; good := good + 1; else bad := bad + 1; out := out || 'VERY LONG WORDS NEVER STOP THE JOIN IS WRONG; '; end if;
    else if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_in' from public.crm_contacts where id = a) and (select marketing_consent = 'opted_out' and archived_at is null from public.crm_contacts where id = b)), false) then out := out || 'someone else: two people, each with their own answer; '; good := good + 1; else bad := bad + 1; out := out || 'SOMEONE ELSE: TWO PEOPLE, EACH WITH THEIR OWN ANSWER IS WRONG; '; end if; end if;
  end loop;

  -- ── the newer record is not archived, because something else still names it: the no is on the kept record all the same ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rntwo', 'other', 'opted_in') returning id into a;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rntwo', 'other', 'opted_out', 'Rn told you no') returning id into b;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rntwo', a) returning id into lk;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'lawyer_link', gen_random_uuid(), 'new', 'Same name as Rntwo', a) returning id into lk2;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' from public.crm_contacts where id = a) and (select archived_at is null and status = 'active' and marketing_consent = 'opted_out' from public.crm_contacts where id = b)), false) then out := out || 'still named elsewhere: not archived, and the no is on both; '; good := good + 1; else bad := bad + 1; out := out || 'STILL NAMED ELSEWHERE: NOT ARCHIVED, AND THE NO IS ON BOTH IS WRONG; '; end if;
  j := public.agent_person_link_resolve(lk2, true);
  if coalesce((not (j ? 'said') and (select marketing_consent = 'opted_out' from public.crm_contacts where id = a) and (select archived_at is not null from public.crm_contacts where id = b) and (select count(*) = 1 from public.crm_contact_changes where contact_id = a and what = 'consent')), false) then out := out || 'the last join: archived, told once only; '; good := good + 1; else bad := bad + 1; out := out || 'THE LAST JOIN: ARCHIVED, TOLD ONCE ONLY IS WRONG; '; end if;

  -- ── from the real screens: quick capture, and a property file ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnlead Rnone', 'other', 'opted_in') returning id into a;
  r := public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnlead Rnone","email":"rnlead@example.test"}'); b := (r->'person'->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid and doubt_contact_id = a;
  perform public.agent_contact_save(b, '{"consent":{"state":"opted_out","how":"Rn told you no"}}');
  j := public.agent_person_link_resolve(lk, true);
  if coalesce(((j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' from public.crm_contacts where id = a) and (select contact_id = a from public.leads where id = (r->>'id')::uuid) and (select archived_at is not null and custom->>'joined_to' = a::text from public.crm_contacts where id = b)), false) then out := out || 'a lead: joined as before, with the no; '; good := good + 1; else bad := bad + 1; out := out || 'A LEAD: JOINED AS BEFORE, WITH THE NO IS WRONG; '; end if;
  insert into public.properties (address) values ('1 Rnjoin Street, Rnvale') returning id into pid; insert into public.properties (address) values ('2 Rnjoin Street, Rnvale') returning id into pid2;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rnfile Rnkept', 'rnfile@example.test', 'owner', 1) returning contact_id into a;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid2, 'Rnother Rnnewer', 'rnfile@example.test', 'owner', 1) returning id, contact_id into row1, b;
  select id into lk from public.person_links where source = 'property_people' and source_id = row1 and doubt_contact_id = a;
  update public.crm_contacts set marketing_consent = 'opted_in' where id = a; update public.crm_contacts set status = 'do_not_contact' where id = b;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((a <> b and (j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' and status = 'do_not_contact' from public.crm_contacts where id = a) and (select contact_id = a from public.property_people where id = row1) and (select is_current from public.crm_property_links where contact_id = a and property_id = pid2 and role = 'owner')), false) then out := out || 'a property file: joined as before, with the no; '; good := good + 1; else bad := bad + 1; out := out || 'A PROPERTY FILE: JOINED AS BEFORE, WITH THE NO IS WRONG; '; end if;

  -- ── a chain: C's question names B, B's names A, and only C said no. "Same person" on B, then on C: the no is on A, and Tim is told ──
  -- from property files, each question asked by the database itself (a shared email address). D's names C: a longer chain
  insert into public.properties (address) values ('3 Rnjoin Street, Rnvale') returning id into pid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rnaa Rnchain', 'rnch1@example.test', 'owner', 1) returning contact_id into a;
  insert into public.properties (address) values ('4 Rnjoin Street, Rnvale') returning id into pid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rnbb Rnchainb', 'rnch1@example.test', 'owner', 1) returning contact_id into b;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (b, 'email', 'rnch2@example.test', false, 'tim');
  insert into public.properties (address) values ('5 Rnjoin Street, Rnvale') returning id into pid2;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid2, 'Rncc Rnchainc', 'rnch2@example.test', 'owner', 1) returning id, contact_id into row1, c;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rndd Rnchaind', 'other', 'unknown') returning id into d;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (d, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rncc', c) returning id into lk3;
  select id into lk from public.person_links where source = 'property_people' and contact_id = b and doubt_contact_id = a; select id into lk2 from public.person_links where source_id = row1 and contact_id = c and doubt_contact_id = b;
  update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Rn asked for them' where id = a; update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'Rn told you no' where id = c;
  select to_jsonb(x) - 'doubt_contact_id' - 'updated_at' into row0 from public.person_links x where x.id = lk2; select to_jsonb(x) into row3 from public.person_links x where x.id = lk3;
  j := public.agent_person_link_resolve(lk, true);
  if coalesce((lk is not null and lk2 is not null and not (j ? 'said') and (select archived_at is not null from public.crm_contacts where id = b) and (select doubt_contact_id = a and to_jsonb(x) - 'doubt_contact_id' - 'updated_at' = row0 from public.person_links x where id = lk2)
    and (select to_jsonb(x) = row3 from public.person_links x where id = lk3)), false) then out := out || 'a chain of files: the question that named the archived record names the kept one, otherwise as it was, and a question about someone else is left alone; '; good := good + 1; else bad := bad + 1; out := out || 'A CHAIN OF FILES: THE QUESTION THAT NAMED THE ARCHIVED RECORD NAMES THE KEPT ONE, OTHERWISE AS IT WAS, AND A QUESTION ABOUT SOMEONE ELSE IS LEFT ALONE IS WRONG; '; end if;
  j := public.agent_person_link_resolve(lk2, true);
  if coalesce(((j->'said'->>'emails_no')::boolean and (j->>'contact_id')::uuid = a and (select marketing_consent = 'opted_out' and consent_source = 'Rn told you no' and archived_at is null from public.crm_contacts where id = a) and (select marketing_consent = 'unknown' from public.crm_contacts where id = b)
    and (select archived_at is not null from public.crm_contacts where id = c) and (select contact_id = a from public.property_people where id = row1) and (select is_current from public.crm_property_links where contact_id = a and property_id = pid2 and role = 'owner')), false) then out := out || 'a chain of files: the no lands on the record he kept, he is told, and the file points at it; '; good := good + 1; else bad := bad + 1; out := out || 'A CHAIN OF FILES: THE NO LANDS ON THE RECORD HE KEPT, HE IS TOLD, AND THE FILE POINTS AT IT IS WRONG; '; end if;
  if coalesce(((select doubt_contact_id = a and doubt = 'Same name as Rncc' from public.person_links where id = lk3)), false) then out := out || 'a longer chain: the next question names the kept record in its turn; '; good := good + 1; else bad := bad + 1; out := out || 'A LONGER CHAIN: THE NEXT QUESTION NAMES THE KEPT RECORD IN ITS TURN IS WRONG; '; end if;

  -- from leads, through lead_person_join: the goal's own page asks about the kept record
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnaa Rngoal', 'other', 'opted_in') returning id into a;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (a, 'email', 'rngo1@example.test', true, 'tim');
  r := public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnbb Rngoalb","email":"rngo1@example.test"}'); b := (r->'person'->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid and doubt_contact_id = a;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (b, 'email', 'rngo2@example.test', false, 'tim');
  r := public.agent_lead_create('{"kind":"buyer","place":"Rnvale","name":"Rncc Rngoalc","email":"rngo2@example.test"}'); c := (r->'person'->>'contact_id')::uuid; row1 := (r->>'id')::uuid;
  select id into lk2 from public.person_links where source = 'lead' and source_id = row1 and doubt_contact_id = b;
  perform public.agent_contact_save(c, '{"consent":{"state":"opted_out","how":"Rn told you no"}}');
  j := public.agent_person_link_resolve(lk, true); r := public.agent_lead_get(row1)->'doubts';
  if coalesce((lk is not null and lk2 is not null and not (j ? 'said') and (select archived_at is not null and custom->>'joined_to' = a::text from public.crm_contacts where id = b) and jsonb_array_length(r) = 1 and (r->0->>'other_id')::uuid = a and r->0->>'other_name' = 'Rnaa Rngoal' and (r->0->>'contact_id')::uuid = c), false) then out := out || 'a chain of leads: the goal asks about the kept record, by name; '; good := good + 1; else bad := bad + 1; out := out || 'A CHAIN OF LEADS: THE GOAL ASKS ABOUT THE KEPT RECORD, BY NAME IS WRONG; '; end if;
  j := public.agent_person_link_resolve(lk2, true);
  if coalesce(((j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' and consent_source = 'Rn told you no' from public.crm_contacts where id = a) and (select contact_id = a from public.leads where id = row1) and (select archived_at is not null and custom->>'joined_to' = a::text from public.crm_contacts where id = c)
    and jsonb_array_length(public.agent_lead_get(row1)->'doubts') = 0), false) then out := out || 'a chain of leads: the no lands on the record he kept, he is told, and the goal is theirs; '; good := good + 1; else bad := bad + 1; out := out || 'A CHAIN OF LEADS: THE NO LANDS ON THE RECORD HE KEPT, HE IS TOLD, AND THE GOAL IS THEIRS IS WRONG; '; end if;

  -- ── each asks about the other: the first answer answers both, so a later tap can't archive the kept record as well ──
  foreach src in array array['offer_signer', 'lead'] loop
    if src = 'lead' then
      r := public.agent_lead_create('{"kind":"seller","place":"Rnvale","name":"Rnmutual lead"}'); a := (r->'person'->>'contact_id')::uuid; row1 := (r->>'id')::uuid;
      insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (a, 'email', 'rnmutual@example.test', true, 'tim');   -- both on one goal: the later tap moved everything off the kept record
      r := public.agent_lead_people_add(row1, '{"name":"Rnother Rnmutual","part":"co_owner","email":"rnmutual@example.test"}'); b := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead_person' and contact_id = b and doubt_contact_id = a;
      update public.person_links set doubt = 'Same name as Rnmutual', doubt_contact_id = b where source = 'lead' and source_id = row1 and contact_id = a returning id into lk2;
    else
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnmutual one', 'other', 'opted_in') returning id into a;
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnmutual two', 'other', 'opted_out') returning id into b;
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, src, gen_random_uuid(), 'new', 'Same name as Rnmutual', a) returning id into lk;
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (a, src, gen_random_uuid(), 'new', 'Same name as Rnmutual', b) returning id into lk2;
    end if;
    j := public.agent_person_link_resolve(lk, true);
    if coalesce((lk is not null and lk2 is not null and (select contact_id = a and matched_by = 'tim' and doubt is null and doubt_contact_id is null and resolved_at is not null and resolved_by = agent::jsonb->>'email' from public.person_links where id = lk2)), false) then out := out || 'each asks about the other: both are answered, marked as his answer; '; good := good + 1; else bad := bad + 1; out := out || 'EACH ASKS ABOUT THE OTHER: BOTH ARE ANSWERED, MARKED AS HIS ANSWER IS WRONG; '; end if;
    begin perform public.agent_person_link_resolve(lk2, true); bad := bad + 1; out := out || 'THE OTHER QUESTION ANSWERED AGAIN WAS ALLOWED; '; exception when others then if position('Nothing to check here' in sqlerrm) > 0 then out := out || 'the other question answered again: refused; '; good := good + 1; else bad := bad + 1; out := out || 'THE OTHER QUESTION ANSWERED AGAIN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
    if coalesce(((select archived_at is null and status = 'active' from public.crm_contacts where id = a) and (select archived_at is not null from public.crm_contacts where id = b)), false) then out := out || 'each asks about the other: the kept record is never archived; '; good := good + 1; else bad := bad + 1; out := out || 'EACH ASKS ABOUT THE OTHER: THE KEPT RECORD IS NEVER ARCHIVED IS WRONG; '; end if;
  end loop;

  -- a question that asks him to split a name is not about the pair: it stays, and no longer names the archived record
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnsplit one', 'other', 'opted_in') returning id into a; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnsplit two', 'other', 'unknown') returning id into b;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rnsplit', a) returning id into lk;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (a, 'offer_signer', gen_random_uuid(), 'new', 'This name looks like more than one person (Rnsplit one and two). Split it into one record each.', b) returning id into lk2;
  perform public.agent_person_link_resolve(lk, true);
  if coalesce(((select doubt like 'This name looks like more than one person%' and doubt_contact_id is null and matched_by = 'new' and resolved_at is null from public.person_links where id = lk2) and (select archived_at is not null from public.crm_contacts where id = b)), false) then out := out || 'a question that asks him to split a name stays open, and names nobody else; '; good := good + 1; else bad := bad + 1; out := out || 'A QUESTION THAT ASKS HIM TO SPLIT A NAME STAYS OPEN, AND NAMES NOBODY ELSE IS WRONG; '; end if;

  -- ── the kept record is an archived one: a question still names the record the join was made to, and a no still lands there ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, status, archived_at) values ('person', 'Rnaway one', 'other', 'opted_in', 'archived', now()) returning id into a;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnaway two', 'other', 'unknown') returning id into b; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnaway three', 'other', 'opted_out') returning id into c;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rnaway', a) returning id into lk;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rnaway', b) returning id into lk2;
  perform public.agent_person_link_resolve(lk, true); j := public.agent_person_link_resolve(lk2, true);
  if coalesce(((j->>'contact_id')::uuid = a and (j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' and status = 'archived' from public.crm_contacts where id = a)), false) then out := out || 'a chain to an archived record: the no lands on it; '; good := good + 1; else bad := bad + 1; out := out || 'A CHAIN TO AN ARCHIVED RECORD: THE NO LANDS ON IT IS WRONG; '; end if;

  -- ── the newer record stays, because it has an AML file, or because he says someone else: every question that names it is left alone ──
  foreach f in array array['aml', 'someone else'] loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnstays one', 'other', 'opted_in') returning id into a; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rnstays two', 'other', 'opted_out', 'Rn told you no') returning id into b;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rnstays three', 'other', 'unknown') returning id into c;
    if f = 'aml' then insert into public.agreements (property_id) values (pid2) returning id into e; insert into public.aml_files (agreement_id, contact_id) values (e, b); end if;
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rnstays', a) returning id into lk;
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c, 'offer_signer', gen_random_uuid(), 'new', 'Same name as Rnstays', b) returning id into lk2;
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (a, 'lawyer_link', gen_random_uuid(), 'new', 'Same name as Rnstays', b) returning id into lk3;
    select jsonb_agg(to_jsonb(x) order by x.id) into row0 from public.person_links x where x.id in (lk2, lk3);
    j := public.agent_person_link_resolve(lk, f = 'aml'); select jsonb_agg(to_jsonb(x) order by x.id) into row3 from public.person_links x where x.id in (lk2, lk3);
    if f = 'aml' then if coalesce(((j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' from public.crm_contacts where id = a) and (select archived_at is null and status = 'active' and marketing_consent = 'opted_out' from public.crm_contacts where id = b) and (select contact_id = b from public.aml_files where agreement_id = e)), false) then out := out || 'an aml file keeps the newer record: not archived, its file still its own, and the no is on both; '; good := good + 1; else bad := bad + 1; out := out || 'AN AML FILE KEEPS THE NEWER RECORD: NOT ARCHIVED, ITS FILE STILL ITS OWN, AND THE NO IS ON BOTH IS WRONG; '; end if; end if;
    if coalesce((row0 = row3), false) then out := out || 'the newer record stays: the questions that name it are left alone; '; good := good + 1; else bad := bad + 1; out := out || 'THE NEWER RECORD STAYS: THE QUESTIONS THAT NAME IT ARE LEFT ALONE IS WRONG; '; end if;
  end loop;

  -- ── a second run stops, and the undo steps put it back exactly ──
  begin execute $m2$do $guard$
begin
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.agent_person_link_resolve(uuid,boolean)')) is distinct from '70b29adf85abc6e517bb1e750478bc95' then
    raise exception 'STOPPED: agent_person_link_resolve is not the function 083 was written from. Read it again and put 083''s marked lines into it';
  end if;
  if to_regprocedure('public.contact_take(uuid,boolean,uuid[],uuid[],text,uuid[],uuid[])') is null or to_regprocedure('public.contact_change_put(uuid,text,uuid,text,jsonb,jsonb,jsonb,uuid)') is null then
    raise exception 'STOPPED: contact_take or contact_change_put (072) is not here';
  end if;
end $guard$;

create function public.person_carry_no(p_dup uuid, p_target uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts; c public.crm_contacts; em public.crm_contact_methods; how text; ts timestamptz;
begin
  if p_dup is null or p_target is null or p_dup = p_target then return false; end if;
  perform public.contact_take(p_dup, true);
  perform public.contact_take(p_target, false);
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null then return false; end if;
  update public.crm_contact_methods m set opted_out_at = q.at
    from (select x.kind, x.value_norm, min(x.opted_out_at) as at from public.crm_contact_methods x where x.contact_id = d.id and x.opted_out_at is not null and x.value_norm <> '' group by x.kind, x.value_norm) q
   where m.contact_id = t.id and m.opted_out_at is null and m.value_norm = q.value_norm and (m.kind = q.kind or (m.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone')));
  update public.crm_contacts set status = 'do_not_contact' where id = t.id and d.status = 'do_not_contact' and status in ('active', 'inactive');
  if t.marketing_consent = 'opted_out' then return false; end if;
  select * into em from public.crm_contact_methods x where x.contact_id = d.id and x.kind = 'email' and x.opted_out_at is not null order by x.opted_out_at limit 1;
  if d.marketing_consent = 'opted_out' then how := nullif(btrim(d.consent_source), ''); ts := d.consent_at;
  elsif (t.marketing_consent = 'opted_in' and (em.id is not null or d.status = 'do_not_contact')) or (d.status = 'do_not_contact' and t.status not in ('active', 'inactive', 'do_not_contact')) then
    how := 'From the record joined on ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || ': ' || case when em.id is not null then 'no to emails at ' || em.value else 'do not contact' end;
    ts := em.opted_out_at;
  else return false; end if;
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
end $function$;$m2$; bad := bad + 1; out := out || 'APPLYING IT TWICE, OR OVER A CHANGED JOIN WAS ALLOWED; '; exception when others then if position('STOPPED: agent_person_link_resolve is not the function' in sqlerrm) > 0 then out := out || 'applying it twice, or over a changed join: refused; '; good := good + 1; else bad := bad + 1; out := out || 'APPLYING IT TWICE, OR OVER A CHANGED JOIN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  execute def_before; drop function if exists public.person_carry_no(uuid, uuid);
  if coalesce((pg_get_functiondef('public.agent_person_link_resolve(uuid,boolean)'::regprocedure) = def_before and md5(def_before) = '70b29adf85abc6e517bb1e750478bc95' and (select p.proacl::text from pg_proc p where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure) = acl_before), false) then out := out || 'the undo steps put the join back as it was; '; good := good + 1; else bad := bad + 1; out := out || 'THE UNDO STEPS PUT THE JOIN BACK AS IT WAS IS WRONG; '; end if;

  raise exception 'ROLLBACK % checks as expected, % wrong. %', good, bad, out;
end $t$;
