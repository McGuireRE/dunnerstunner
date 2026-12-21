-- 072: Contact profiles: every contact in People fully editable, with a full profile and every change kept with Undo
-- (onboarding/CONTACT-PROFILES-PLAN.md). Tim, 21 December 2026: 3:27pm "it looks like all contacts need the upgrade so that they are fully
-- editable and have a full profile"; 8:25pm "All as recommended.  Build it"; 8:34pm card "Start now, on its own branch". Written and
-- tested on the local stand-in only (tests/contact-profiles-rollback.js, tests/contact-profiles-race.js); NOT applied. Review fixes of
-- 21 December 2026 marked "(review)", the second round's "(review 2)", the third's "(review 3)", the fourth's "(review 4)".
--
-- Additive. Nothing is dropped and no stored row changes:
--   crm_contacts            three new nullable columns: how_met (checked list), met_on, how_met_note (200 at most).
--   crm_contact_changes     new: one row per change Tim makes to a person (Records map row added first, 21 December 2026). Tim reads
--                           it; nobody writes it but the functions below; rows never change (no_change(), as property_events).
--   agent_contact_save, agent_contact_method, agent_contact_owns, agent_person_get, lead_person_json: replaced from their LIVE
--                           definitions (pg_get_functiondef md5 before: 28fd711d1a43c0c0127918aff43ef9ba, 57ac6169ca95aa42060c4914352d78c6,
--                           4aa0d1913c0f9e8eade37101aeffc1dd, e881a3f69b829dc977bbe579ca0bda64, f625dbdf6e590313a3936a181e50d9c3) with
--                           only the lines marked 072 changed or added. Same signature, security, search_path and grants.
--   agent_person_around, agent_person_change_undo, agent_person_pick (read only): new, Tim's (security definer, is_agent first, closed
--                           to PUBLIC and anon).
--   contact_* helpers: new, internal (nobody may call them directly).
-- Never written here: agreement_people (signed and sent copies stay), offer signers, lawyer links, report_signups (what a sales report
-- reader typed stays). A prelisting's contact_email changes only with Tim's confirmed change of a sign-in email; its name never.
-- No trigger, guard or policy on signed records is touched; no signature or fingerprint changes.
--
-- Locks (the plan's A9; onboarding memory, portal-db-locking): Tim's own taps lock leads, people and person links in opposite orders, so
-- every function here that writes takes all the rows it will write in one go WITHOUT WAITING (contact_take: one begin ... exception when
-- lock_not_available block, each row nowait; if one is held, the block lets go of everything, pauses 0.05, 0.1, 0.2, then 0.4 s, each give
-- or take a fifth, and tries again, 8 tries in all, about 2.4 s; still busy: "Busy, try again" with nothing kept). The set of linked
-- property file rows is read again once they are held, and a change means another try. Proof: tests/contact-profiles-race.js.

-- ── 1. How they met ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_contacts add column how_met text, add column met_on date, add column how_met_note text;
alter table public.crm_contacts add constraint crm_contacts_how_met_check
  check (how_met is null or how_met in ('door_knocking', 'open_home', 'event', 'referral', 'sales_report', 'online', 'letter', 'phone', 'other'));
alter table public.crm_contacts add constraint crm_contacts_how_met_note_check check (how_met_note is null or length(how_met_note) <= 200);

-- ── 2. Every change Tim makes to a person ────────────────────────────────────────────────────────────────────────────────────────────
create table public.crm_contact_changes (
  id uuid primary key default gen_random_uuid(),
  contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  at timestamptz not null default now(),
  by text not null default '' check (length(by) <= 254),
  what text not null check (what in ('names', 'temperature', 'how_met', 'consent', 'notes', 'want', 'method_add', 'method_edit', 'method_remove',
    'method_main', 'method_opt_out', 'method_given', 'owns_add', 'owns_remove', 'around_add', 'around_remove')),
  target uuid,
  label text not null check (length(label) <= 400),
  before jsonb not null default '{}'::jsonb check (jsonb_typeof(before) = 'object'),
  after jsonb not null default '{}'::jsonb check (jsonb_typeof(after) = 'object'),
  copies jsonb not null default '[]'::jsonb check (jsonb_typeof(copies) = 'array'),
  undo_of uuid references public.crm_contact_changes(id)
);
create index crm_contact_changes_contact on public.crm_contact_changes (contact_id, at desc);
create index crm_contact_changes_undo_of on public.crm_contact_changes (undo_of) where undo_of is not null;
alter table public.crm_contact_changes enable row level security;
create policy crm_contact_changes_agent_read on public.crm_contact_changes for select to authenticated using (public.is_agent());
revoke all on public.crm_contact_changes from anon;
revoke insert, update, delete, truncate, trigger, references on public.crm_contact_changes from authenticated;
create trigger crm_contact_changes_immutable before update or delete on public.crm_contact_changes for each row execute function public.no_change();
comment on table public.crm_contact_changes is '072: one row per change Tim makes to a person (People). Written only by the agent_contact_*, agent_person_around and agent_person_change_undo functions; never changed or deleted.';

-- ── 3. Helpers (internal) ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- how a person is named in a refusal or a label
create function public.contact_who(c public.crm_contacts) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), ''), 'This person')
$$;
-- a value in a label: "none" when empty, cut to fit
create function public.contact_lbl(v text) returns text language sql immutable set search_path = public as $$
  select case when btrim(coalesce(v, '')) = '' then 'none' else left(btrim(v), 80) end
$$;
create function public.contact_day(d date) returns text language sql immutable set search_path = public as $$
  select to_char(d, 'FMDD Mon YYYY')
$$;
create function public.contact_temp_word(t text) returns text language sql immutable set search_path = public as $$
  select case t when 'dormant' then 'Dormant' when 'warming' then 'Warming' when 'timeframe' then 'Has a timeframe' when 'in_transaction' then 'In a transaction' else coalesce(t, 'none') end
$$;
create function public.contact_how_word(h text) returns text language sql immutable set search_path = public as $$
  select case h when 'door_knocking' then 'Door knocking' when 'open_home' then 'Open home' when 'event' then 'Event' when 'referral' then 'Referral'
    when 'sales_report' then 'Sales report' when 'online' then 'Online' when 'letter' then 'Letter' when 'phone' then 'Phone call' when 'other' then 'Other' else 'Not noted' end
$$;
create function public.contact_kind_word(k text, l text) returns text language sql immutable set search_path = public as $$
  select case k when 'email' then 'Email' when 'mobile' then 'Mobile' when 'phone' then 'Phone' when 'address' then 'Postal address' when 'website' then 'Website'
    else coalesce(nullif(btrim(l), ''), 'Social or message app') end
$$;
-- a person's names, in the shape a 'names' change keeps
create function public.contact_names_json(c public.crm_contacts) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('first', c.first_name, 'last', c.last_name, 'preferred', c.preferred_name, 'legal', c.legal_name, 'firm', c.organisation_name, 'display_name', c.display_name)
$$;
-- a person's own want (crm_profiles), in the shape a 'want' change keeps; '{}' when there is none
create function public.contact_want_state(p_id uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('id', w.id, 'contact_id', w.contact_id, 'lead_id', w.lead_id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe,
      'price_expectation', w.price_expectation, 'price_min', w.price_min, 'price_max', w.price_max, 'bedrooms_min', w.bedrooms_min, 'suburbs', to_jsonb(w.suburbs),
      'criteria', w.criteria, 'notes', w.notes) from public.crm_profiles w where w.id = p_id), '{}'::jsonb)
$$;
-- one change row (the only insert into crm_contact_changes); clock_timestamp keeps changes in one call in order
create function public.contact_change_put(p_contact uuid, p_what text, p_target uuid, p_label text, p_before jsonb, p_after jsonb, p_copies jsonb default '[]'::jsonb, p_undo_of uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare i uuid;
begin
  insert into public.crm_contact_changes (contact_id, at, by, what, target, label, before, after, copies, undo_of)
  values (p_contact, clock_timestamp(), left(coalesce(auth.jwt()->>'email', ''), 254), p_what, p_target, left(coalesce(nullif(btrim(p_label), ''), 'Changed'), 400),
          coalesce(p_before, '{}'::jsonb), coalesce(p_after, '{}'::jsonb), coalesce(p_copies, '[]'::jsonb), p_undo_of)
  returning id into i;
  return i;
end $$;
-- (review) a yes or no from a request: null when it isn't there; anything that isn't a yes or no is a plain refusal, never a technical error
create function public.contact_bool(p jsonb, k text) returns boolean language plpgsql immutable security definer set search_path = public as $$
begin
  if jsonb_typeof(p) is distinct from 'object' or coalesce(jsonb_typeof(p->k), 'null') = 'null' then return null; end if;
  begin
    return (p->>k)::boolean;
  exception when others then
    raise exception 'Something in that request wasn''t right';
  end;
end $$;
-- (review) A copy onto a property file row or a prelisting holds that row on this person only while it is written: its link is marked
-- 'tim' (so person_link, the row's trigger, keeps it on them), and afterwards contact_unpin puts the link's own match back as it was
-- (matched_by and its doubt). So a row the file later reuses for someone else is matched afresh and moves to them.
create function public.contact_pin(p_link uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare sv jsonb;
begin
  select jsonb_build_object('id', x.id, 'matched_by', x.matched_by, 'doubt', x.doubt, 'doubt_contact_id', x.doubt_contact_id, 'resolved_at', x.resolved_at, 'resolved_by', x.resolved_by)
    into sv from public.person_links x where x.id = p_link;
  update public.person_links set matched_by = 'tim', updated_at = now() where id = p_link and matched_by <> 'tim';
  return sv;
end $$;
create function public.contact_unpin(p_saved jsonb, p_contact uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_saved is null or p_saved->>'id' is null then return; end if;
  update public.person_links set matched_by = p_saved->>'matched_by', doubt = p_saved->>'doubt', doubt_contact_id = (p_saved->>'doubt_contact_id')::uuid,
    resolved_at = (p_saved->>'resolved_at')::timestamptz, resolved_by = p_saved->>'resolved_by'
   where id = (p_saved->>'id')::uuid and contact_id = p_contact;
end $$;
-- (review) the person has answers to Tim's questions: any email of theirs not marked found reads them (qa_mine)
create function public.contact_has_answers(p_contact uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.qa_answers a where a.contact_id = p_contact)
$$;
-- (review 2) An email on another person's record (not archived) is refused, the same way wherever Tim gives a person an email (an edit,
-- an add, the Undo of a removal), with that person's id in the error detail ("person:<id>") so the page links to them. Two people
-- holding one email would let each read the other's answers (qa_mine).
-- (review 3) who that is (null: nobody), so Undo is not offered where it would be refused (contact_change_can_undo)
create function public.contact_email_holder(p_contact uuid, p_em text) returns uuid language sql stable security definer set search_path = public as $$
  select o.id from public.crm_contacts o
   where lower(btrim(coalesce(p_em, ''))) <> '' and o.id <> p_contact and o.archived_at is null
     and exists (select 1 from public.crm_contact_methods y where y.contact_id = o.id and y.kind = 'email' and y.value_norm = lower(btrim(coalesce(p_em, ''))))
   order by o.created_at, o.id limit 1
$$;
create function public.contact_email_other(p_contact uuid, p_em text) returns void language plpgsql stable security definer set search_path = public as $$
declare oid uuid := public.contact_email_holder(p_contact, p_em); onm text;
begin
  if oid is null then return; end if;
  select public.contact_who(o) into onm from public.crm_contacts o where o.id = oid;
  raise exception using message = format('That email is on %s''s record', onm), detail = 'person:' || oid::text;
end $$;

-- Takes, without waiting, every row a change to this person may write: the person, their ways to reach them, their own wants, the
-- relationship rows and other people given, and (p_files) their links to property files and prelistings, those rows, the places of the
-- prelistings and their property links; then the property_people and prelisting rows a recorded copy names (p_pp, p_pl), and an
-- advisory key (p_key). All in one block: if any is held elsewhere, everything taken goes, it pauses and tries again (8 tries, jittered
-- 0.05 to 0.4 s, about 2.4 s), then "Busy, try again" with nothing kept. Once held, the set of linked rows is read again; a change
-- (a row linked in between) means another try, so nothing chosen by the first read is written unheld.
create function public.contact_take(p_contact uuid, p_files boolean, p_others uuid[] default '{}'::uuid[], p_rels uuid[] default '{}'::uuid[],
  p_key text default null, p_pp uuid[] default '{}'::uuid[], p_pl uuid[] default '{}'::uuid[])
returns void language plpgsql security definer set search_path = public as $$
declare ids uuid[]; ids2 uuid[];
begin
  for i in 1 .. 8 loop
    begin
      perform 1 from public.crm_contacts where id = p_contact for no key update nowait;
      perform 1 from public.crm_contact_methods where contact_id = p_contact for update nowait;
      perform 1 from public.crm_profiles where contact_id = p_contact and lead_id is null for no key update nowait;
      if coalesce(array_length(p_rels, 1), 0) > 0 then perform 1 from public.crm_relationships where id = any (p_rels) for update nowait; end if;
      if coalesce(array_length(p_others, 1), 0) > 0 then perform 1 from public.crm_contacts where id = any (p_others) for key share nowait; end if;
      if p_files then
        ids := array(select x.id from public.person_links x where x.contact_id = p_contact and x.source in ('property_people', 'prelisting') order by x.id);
        perform 1 from public.person_links where id = any (ids) for update nowait;
        perform 1 from public.property_people pp where pp.id in (select x.source_id from public.person_links x where x.id = any (ids) and x.source = 'property_people') for no key update nowait;
        perform 1 from public.prelistings pl where pl.id in (select x.source_id from public.person_links x where x.id = any (ids) and x.source = 'prelisting') for no key update nowait;
        perform 1 from public.properties pr where pr.id in (select pl.property_id from public.prelistings pl join public.person_links x on x.source = 'prelisting' and x.source_id = pl.id where x.id = any (ids)) for no key update nowait;
        perform 1 from public.crm_property_links where contact_id = p_contact for no key update nowait;
      end if;
      if coalesce(array_length(p_pp, 1), 0) > 0 then
        perform 1 from public.property_people where id = any (p_pp) for no key update nowait;
        perform 1 from public.person_links where source = 'property_people' and source_id = any (p_pp) for update nowait;
      end if;
      if coalesce(array_length(p_pl, 1), 0) > 0 then
        perform 1 from public.prelistings where id = any (p_pl) for no key update nowait;
        perform 1 from public.person_links where source = 'prelisting' and source_id = any (p_pl) for update nowait;
        perform 1 from public.properties pr where pr.id in (select pl.property_id from public.prelistings pl where pl.id = any (p_pl)) for no key update nowait;
      end if;
      if p_key is not null and not pg_try_advisory_xact_lock(hashtext(p_key)) then
        raise exception using errcode = 'lock_not_available', message = 'The key is busy';
      end if;
      if p_files then
        ids2 := array(select x.id from public.person_links x where x.contact_id = p_contact and x.source in ('property_people', 'prelisting') order by x.id);
        if ids2 is distinct from ids then raise exception using errcode = 'lock_not_available', message = 'Their links changed'; end if;
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

-- An email they sign in with: one on a property_people row linked to them (role not former, the file not removed), or the contact email
-- of an open prelisting linked to them. Answers the rows, the places (addresses), whether a sent appraisal of one of those places
-- lists the email among its recipients, and (review) whether the person has answers to Tim's questions (which any email of theirs not
-- marked found reads: the caller checks the found mark). (review 2) Also the rows among them whose link waits on person_find's doubt "The
-- same email belongs to more than one person." (pp_doubt, pl_doubt) and their places (skipped): an email copy leaves those rows as they
-- are, as the row may be the other person's. person_find's words, matched exactly (live, read 21 December 2026).
create function public.contact_signin(p_contact uuid, p_email text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare em text := lower(btrim(coalesce(p_email, ''))); pp uuid[]; pl uuid[]; props uuid[]; places jsonb; dpp uuid[]; dpl uuid[]; skipped jsonb;
  dbt constant text := 'The same email belongs to more than one person. Check this is the right one.';
begin
  if em = '' then return jsonb_build_object('pp', '[]'::jsonb, 'pl', '[]'::jsonb, 'places', '[]'::jsonb, 'sent_appraisal', false, 'answers', false,
    'pp_doubt', '[]'::jsonb, 'pl_doubt', '[]'::jsonb, 'skipped', '[]'::jsonb); end if;
  pp := array(select r.id from public.person_links x join public.property_people r on r.id = x.source_id
               where x.source = 'property_people' and x.contact_id = p_contact and r.role <> 'former' and not public.property_is_removed(r.property_id)
                 and lower(btrim(r.email)) = em order by r.id);
  pl := array(select r.id from public.person_links x join public.prelistings r on r.id = x.source_id
               where x.source = 'prelisting' and x.contact_id = p_contact and r.status <> 'closed' and lower(btrim(r.contact_email)) = em order by r.id);
  props := array(select r.property_id from public.property_people r where r.id = any (pp) union select r.property_id from public.prelistings r where r.id = any (pl) and r.property_id is not null);
  places := coalesce((select jsonb_agg(a order by a) from (select distinct coalesce(nullif(btrim(pr.address), ''), r.address) a from public.prelistings r left join public.properties pr on pr.id = r.property_id where r.id = any (pl)
      union select distinct btrim(pr.address) from public.property_people r join public.properties pr on pr.id = r.property_id where r.id = any (pp)) q where btrim(coalesce(a, '')) <> ''), '[]'::jsonb);
  dpp := array(select x.source_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pp) and x.doubt = dbt and x.resolved_at is null order by x.source_id);
  dpl := array(select x.source_id from public.person_links x where x.source = 'prelisting' and x.source_id = any (pl) and x.doubt = dbt and x.resolved_at is null order by x.source_id);
  skipped := coalesce((select jsonb_agg(a order by a) from (select distinct coalesce(nullif(btrim(pr.address), ''), nullif(btrim(r.address), ''), 'their property') a from public.prelistings r left join public.properties pr on pr.id = r.property_id where r.id = any (dpl)
      union select distinct coalesce(nullif(btrim(pr.address), ''), 'their property') from public.property_people r join public.properties pr on pr.id = r.property_id where r.id = any (dpp)) q), '[]'::jsonb);
  return jsonb_build_object('pp', to_jsonb(pp), 'pl', to_jsonb(pl), 'places', places, 'pp_doubt', to_jsonb(dpp), 'pl_doubt', to_jsonb(dpl), 'skipped', skipped,
    'sent_appraisal', exists (select 1 from public.appraisal_snapshots s where s.property_id = any (props)
                               and exists (select 1 from jsonb_array_elements(s.recipients) r where lower(btrim(r->>'email')) = em)),
    'answers', public.contact_has_answers(p_contact));
end $$;

-- An unsigned row of an agreement still in progress (not countersigned, ended or cancelled) with this email, linked to this person: the
-- address (refusals only; nothing here writes agreement_people)
create function public.contact_ap_open(p_contact uuid, p_email text) returns text language sql stable security definer set search_path = public as $$
  select coalesce(nullif(btrim(pr.address), ''), 'their property') from public.agreement_people ap join public.agreements a on a.id = ap.agreement_id left join public.properties pr on pr.id = a.property_id
   where btrim(coalesce(p_email, '')) <> '' and a.status not in ('countersigned', 'ended', 'cancelled') and ap.signed_at is null and lower(btrim(ap.email)) = lower(btrim(p_email))
     and (ap.contact_id = p_contact or exists (select 1 from public.person_links x where x.source = 'agreement_people' and x.source_id = ap.id and x.contact_id = p_contact))
   order by a.created_at limit 1
$$;

-- The property_people rows a copy may go to: linked to this person, role not former, the file not removed, and (review) the link not
-- waiting on a "Same person?" doubt (a row that may be someone else gets no copy)
create function public.contact_pp_rows(p_contact uuid) returns table (id uuid, link_id uuid, legal_name text, pref_name text, name_from text, email text, phone text, address text)
language sql stable security definer set search_path = public as $$
  select r.id, x.id, r.legal_name, r.pref_name, r.name_from, r.email, r.phone, coalesce(nullif(btrim(pr.address), ''), 'their property')
    from public.person_links x join public.property_people r on r.id = x.source_id join public.properties pr on pr.id = r.property_id
   where x.source = 'property_people' and x.contact_id = p_contact and r.role <> 'former' and not public.property_is_removed(r.property_id)
     and not (x.doubt is not null and x.resolved_at is null)
   order by pr.address, r.position, r.id
$$;

-- (review 3) A legal name emptied on a person doesn't stay empty while a row linked to them would fill it again: person_link (the rows'
-- triggers) fills an empty legal name from the row's name when that name is not informal and is one person's, and with a new first and
-- last name may move the row to someone else.
-- (review 4) Exactly the rows whose next save would fill it, matching live's triggers (read 21 December 2026):
--   property file rows (person_link_pp; on a change of names, email, phone, role or name_from): linked to them, role not former, the
--     file not removed, a doubted one too (person_link runs on it all the same); informal when the name came from an appraisal
--     (coalesce(name_from, source, '') = 'appraisal'), so such a row never fills it;
--   their lawyer details (lawyer_links, person_link_after; never informal; on a change of the lawyer's name, email, firm or phone):
--     linked to them, the file not removed;
--   an agreement (agreement_people, person_link_ap; never informal; on any update naming legal name, name to call them, email or phone):
--     (review 5) every row linked to them (person_links), signed or not, whatever the agreement's status: person_link_ap runs on a
--     signed row too ("Save adjustments" writes the name to call them and phone on every row of the agreement) and on an ended or
--     cancelled agreement, and person_link fills an empty legal name whatever p_current says; and agreement_person_after (any update of
--     a row on an agreement with a property, not ended or cancelled: id_verified_at from aml_on_lock, user_id from claim_my_agreements)
--     runs merge_property_person, which can make a new property file row (when theirs is former) or update one, and that row's trigger
--     fills it. Matched on person_links only: person_link fills the contact it leaves the row linked to (kept, or found afresh and the
--     link moved), never agreement_people.contact_id as such (on live, 21 Dec 2026, every agreement_people row has a link);
-- each with a non-empty name of one person, spaces taken as person_link takes them. A row with an empty legal name never counts, so a
-- legal name Tim typed can be cleared. p_copies (an Undo's recorded copies): the property file rows as they will be once those copies
-- go back. Answers the place ("the property file for <address>", "the lawyer details on the agreement for <address>", "the agreement
-- for <address>"), or null.
create function public.contact_legal_on_file(p_contact uuid, p_copies jsonb default '[]'::jsonb) returns text
language sql stable security definer set search_path = public as $$
  select q.place from (
    select 1 as k, coalesce(nullif(btrim(pr.address), ''), 'their property') as address, 'the property file for ' || coalesce(nullif(btrim(pr.address), ''), 'their property') as place,
      r.position::int as pos, r.id,
      case when exists (select 1 from jsonb_array_elements(coalesce(p_copies, '[]'::jsonb)) e where e->>'table' = 'property_people' and e->>'id' = r.id::text and e->>'field' = 'legal_name' and e->>'new' = r.legal_name)
        then (select coalesce(e->>'old', '') from jsonb_array_elements(coalesce(p_copies, '[]'::jsonb)) e where e->>'table' = 'property_people' and e->>'id' = r.id::text and e->>'field' = 'legal_name' and e->>'new' = r.legal_name limit 1)
        else r.legal_name end as nm,
      coalesce(case when exists (select 1 from jsonb_array_elements(coalesce(p_copies, '[]'::jsonb)) e where e->>'table' = 'property_people' and e->>'id' = r.id::text and e->>'field' = 'name_from' and e->>'new' is not distinct from r.name_from)
        then (select e->>'old' from jsonb_array_elements(coalesce(p_copies, '[]'::jsonb)) e where e->>'table' = 'property_people' and e->>'id' = r.id::text and e->>'field' = 'name_from' and e->>'new' is not distinct from r.name_from limit 1)
        else r.name_from end, r.source, '') = 'appraisal' as informal
      from public.person_links x join public.property_people r on r.id = x.source_id join public.properties pr on pr.id = r.property_id
     where x.source = 'property_people' and x.contact_id = p_contact and r.role <> 'former' and not public.property_is_removed(r.property_id)
    union all
    select 2, coalesce(nullif(btrim(pr.address), ''), nullif(btrim(a.address), ''), 'their property'), 'the lawyer details on the agreement for ' || coalesce(nullif(btrim(pr.address), ''), nullif(btrim(a.address), ''), 'their property'),   -- (review 5) wording
      0, ll.id, ll.lawyer_name, false
      from public.person_links x join public.lawyer_links ll on ll.id = x.source_id join public.agreements a on a.id = ll.agreement_id left join public.properties pr on pr.id = a.property_id
     where x.source = 'lawyer_link' and x.contact_id = p_contact and not public.property_is_removed(a.property_id)
    union all
    select 3, coalesce(nullif(btrim(pr.address), ''), nullif(btrim(a.address), ''), 'their property'), 'the agreement for ' || coalesce(nullif(btrim(pr.address), ''), nullif(btrim(a.address), ''), 'their property'),
      ap.position::int, ap.id, ap.legal_name, false
      from public.person_links x join public.agreement_people ap on ap.id = x.source_id join public.agreements a on a.id = ap.agreement_id left join public.properties pr on pr.id = a.property_id
     where x.source = 'agreement_people' and x.contact_id = p_contact) q   -- (review 5) every row linked to them, signed or not, any status
   where btrim(regexp_replace(coalesce(q.nm, ''), '\s+', ' ', 'g')) <> '' and not public.person_joint(btrim(regexp_replace(coalesce(q.nm, ''), '\s+', ' ', 'g'))) and not q.informal
   order by q.k, q.address, q.pos, q.id limit 1
$$;

-- A copy onto a property file row runs that row's trigger (person_link), which fills an empty legal or preferred name on the person
-- from the file (and a name shown that is only the email). A copy never changes the person's names: they are put back as they were.
create function public.contact_keep_names(p_contact uuid, p_names jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  update public.crm_contacts set legal_name = p_names->>'legal', preferred_name = p_names->>'preferred', display_name = coalesce(p_names->>'display_name', display_name)
   where id = p_contact and (legal_name is distinct from p_names->>'legal' or preferred_name is distinct from p_names->>'preferred' or display_name is distinct from coalesce(p_names->>'display_name', display_name));
end $$;

-- Names (first, last, preferred, legal, firm). p_display: the name shown, when not first and last (Undo puts back the one it had);
-- p_undo: an empty name shown is allowed (Undo of a person whose name was not known). p_copies: a changed legal or preferred name also
-- goes on the property file rows linked to them (each field only when it changed; an emptied legal name leaves the file's name). The
-- copies are written before the person, so person_link (the file row's trigger) never fills the person from the old file values.
-- (review 3) Emptying the legal name is refused while a row linked to them would fill it again (review 4: contact_legal_on_file).
create function public.contact_names_apply(p_contact uuid, p_names jsonb, p_copies boolean, p_display text default null, p_undo boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; f text; l text; pr text; lg text; fm text; dn text; b jsonb; a jsonb; cps jsonb := '[]'::jsonb; r record; nl text; np text; places text[] := '{}'; sv jsonb;
  wh text;
begin
  if jsonb_typeof(p_names) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  select * into c from public.crm_contacts where id = p_contact;
  f := public.lead_text(p_names, 'first', 200); l := public.lead_text(p_names, 'last', 200); pr := public.lead_text(p_names, 'preferred', 200);
  lg := public.lead_text(p_names, 'legal', 200); fm := public.lead_text(p_names, 'firm', 200);
  dn := coalesce(p_display, btrim(regexp_replace(f || ' ' || l, '\s+', ' ', 'g')));
  if dn = '' and not p_undo then raise exception 'Add their name'; end if;
  if lg <> '' and public.person_joint(lg) then raise exception 'One person''s name only'; end if;
  b := public.contact_names_json(c);
  a := jsonb_build_object('first', nullif(f, ''), 'last', nullif(l, ''), 'preferred', nullif(pr, ''), 'legal', nullif(lg, ''), 'firm', nullif(fm, ''), 'display_name', dn);
  if a = b then return jsonb_build_object('changed', false, 'before', b, 'after', a, 'copies', cps, 'places', '[]'::jsonb); end if;
  -- (review 3) an emptied legal name would not stay empty while a row linked to them would fill it again (contact_legal_on_file): refused.
  -- (review 4) the same rows for an edit and an Undo (whose copies are already put back): a property file row, their lawyer details or an
  -- agreement in progress, each with a name of one person; never a row with an empty legal name. (review 5) Any agreement linked to them,
  -- signed or not, whatever its status.
  if (b->>'legal') is not null and (a->>'legal') is null then
    wh := public.contact_legal_on_file(p_contact);
    if wh is not null then raise exception 'Their legal name is on %. Change it to the right name instead of clearing it.', wh; end if;
  end if;
  if p_copies and ((a->>'legal') is distinct from (b->>'legal') or (a->>'preferred') is distinct from (b->>'preferred')) then
    for r in select * from public.contact_pp_rows(p_contact) loop
      nl := case when (a->>'legal') is distinct from (b->>'legal') and a->>'legal' is not null and r.legal_name is distinct from a->>'legal' then a->>'legal' end;
      np := case when (a->>'preferred') is distinct from (b->>'preferred') and r.pref_name is distinct from coalesce(a->>'preferred', '') then coalesce(a->>'preferred', '') end;
      if nl is null and np is null then continue; end if;
      -- Tim's own say that this row is this person, for this copy only (person_link keeps it on them), then the link's own match back
      sv := public.contact_pin(r.link_id);
      update public.property_people set legal_name = coalesce(nl, legal_name), name_from = case when nl is not null then 'tim' else name_from end, pref_name = coalesce(np, pref_name) where id = r.id;
      perform public.contact_unpin(sv, p_contact);
      if nl is not null then
        cps := cps || jsonb_build_object('table', 'property_people', 'id', r.id, 'field', 'legal_name', 'old', r.legal_name, 'new', nl, 'address', r.address);
        if r.name_from is distinct from 'tim' then cps := cps || jsonb_build_object('table', 'property_people', 'id', r.id, 'field', 'name_from', 'old', r.name_from, 'new', 'tim', 'address', r.address); end if;
      end if;
      if np is not null then cps := cps || jsonb_build_object('table', 'property_people', 'id', r.id, 'field', 'pref_name', 'old', r.pref_name, 'new', np, 'address', r.address); end if;
      places := places || r.address;
    end loop;
  end if;
  update public.crm_contacts set first_name = a->>'first', last_name = a->>'last', preferred_name = a->>'preferred', legal_name = a->>'legal',
    organisation_name = a->>'firm', display_name = dn where id = p_contact;
  return jsonb_build_object('changed', true, 'before', b, 'after', a, 'copies', cps, 'places', coalesce((select jsonb_agg(distinct x) from unnest(places) x), '[]'::jsonb));
end $$;

-- the plain line for a names change: each name that changed, old to new
create function public.contact_names_label(b jsonb, a jsonb) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(concat_ws('; ',
    case when (a->>'display_name') is distinct from (b->>'display_name') then 'Name: ' || public.contact_lbl(b->>'display_name') || ' to ' || public.contact_lbl(a->>'display_name') end,
    case when (a->>'display_name') is not distinct from (b->>'display_name') and ((a->>'first') is distinct from (b->>'first') or (a->>'last') is distinct from (b->>'last'))
      then 'First and last name: ' || public.contact_lbl(concat_ws(' / ', b->>'first', b->>'last')) || ' to ' || public.contact_lbl(concat_ws(' / ', a->>'first', a->>'last')) end,
    case when (a->>'preferred') is distinct from (b->>'preferred') then 'Likes to be called: ' || public.contact_lbl(b->>'preferred') || ' to ' || public.contact_lbl(a->>'preferred') end,
    case when (a->>'legal') is distinct from (b->>'legal') then 'Legal name: ' || public.contact_lbl(b->>'legal') || ' to ' || public.contact_lbl(a->>'legal') end,
    case when (a->>'firm') is distinct from (b->>'firm') then 'Firm: ' || public.contact_lbl(b->>'firm') || ' to ' || public.contact_lbl(a->>'firm') end), ''), 'Names changed')
$$;

-- Change one way to reach them (value, label): the checks of lead_method (kind kept; email lower case and checked; a mobile or phone
-- follows the number). Refused: one they already have; an email on another person's record (their id in the error detail, "person:<id>");
-- an email on an agreement in progress. A sign-in email needs p_confirm (else the answer is needs_confirm, nothing changed). p_copies: a
-- sign-in email's property_people and open prelisting rows, and a phone number's current property_people rows, take the new value (their
-- link held on this person for the copy only: contact_pin, contact_unpin). (review) An email of a person with answers to Tim's questions
-- (one not marked found) needs p_confirm too. Control characters in the value and the platform become spaces, as in notes.
-- (review 2) An email copy skips a row whose link waits on "The same email belongs to more than one person" (skipped: its places).
-- Answers {changed, before, after, copies, places} or {needs_confirm, places, sent_appraisal, answers, skipped}.
create function public.contact_method_edit(p_contact uuid, p_id uuid, p_value text, p_label text, p_confirm boolean, p_copies boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; m public.crm_contact_methods; m2 public.crm_contact_methods;
  v text := btrim(regexp_replace(coalesce(p_value, ''), '[[:cntrl:]]', ' ', 'g')); lb text := nullif(btrim(regexp_replace(coalesce(p_label, ''), '[[:cntrl:]]', ' ', 'g')), '');
  k text; vn text; ag text; si jsonb; cps jsonb := '[]'::jsonb; r record; x uuid; places text[] := '{}'; sv jsonb; ans boolean := false;
begin
  select * into c from public.crm_contacts where id = p_contact;
  select * into m from public.crm_contact_methods where id = p_id and contact_id = p_contact;
  if m.id is null then raise exception 'Not found'; end if;
  if v = '' then raise exception 'Type it first'; end if;
  if length(v) > 300 or length(coalesce(lb, '')) > 60 then raise exception 'That is too long'; end if;
  k := m.kind;
  if k in ('mobile', 'phone') then k := case when public.crm_norm_value('mobile', v) like '02%' then 'mobile' else 'phone' end; end if;
  if k = 'email' then v := lower(v); if v !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if; end if;
  vn := public.crm_norm_value(k, v);
  if k = m.kind and v = m.value and lb is not distinct from m.label then return jsonb_build_object('changed', false, 'before', to_jsonb(m), 'after', to_jsonb(m)); end if;
  if exists (select 1 from public.crm_contact_methods y where y.contact_id = p_contact and y.kind = k and y.value_norm = vn and y.id <> m.id) then raise exception 'They already have this'; end if;
  if k = 'email' and vn <> m.value_norm then perform public.contact_email_other(p_contact, vn); end if;
  if m.kind = 'email' and vn <> m.value_norm then
    ag := public.contact_ap_open(p_contact, m.value_norm);
    if ag is not null then raise exception '% has an agreement in progress for %. Change their email on the agreement first.', public.contact_who(c), ag; end if;
    si := public.contact_signin(p_contact, m.value_norm);
    ans := coalesce((si->>'answers')::boolean, false) and m.got is distinct from 'found';   -- (review) qa_mine: this email reads their answers
    if (jsonb_array_length(si->'pp') + jsonb_array_length(si->'pl') > 0 or ans) and not coalesce(p_confirm, false) then
      return jsonb_build_object('needs_confirm', 'signin', 'places', si->'places', 'sent_appraisal', si->'sent_appraisal', 'answers', ans,
        'skipped', case when p_copies then si->'skipped' else '[]'::jsonb end);   -- (review 2) the places a copy leaves as they are
    end if;
  end if;
  update public.crm_contact_methods set kind = k, value = v, label = lb where id = m.id returning * into m2;
  if p_copies and m.kind = 'email' and vn <> m.value_norm and si is not null then
    -- (review 2) not onto a row whose link waits on "The same email belongs to more than one person": it stays as it is
    for x in select y::uuid from jsonb_array_elements_text(si->'pp') y where not (si->'pp_doubt') ? y loop
      select r0.email, coalesce(nullif(btrim(pr.address), ''), 'their property') as address into r from public.property_people r0 join public.properties pr on pr.id = r0.property_id where r0.id = x;
      sv := public.contact_pin((select y.id from public.person_links y where y.source = 'property_people' and y.source_id = x));
      update public.property_people set email = v where id = x and lower(btrim(email)) = m.value_norm;
      if found then cps := cps || jsonb_build_object('table', 'property_people', 'id', x, 'field', 'email', 'old', r.email, 'new', v, 'address', r.address); places := places || r.address; end if;
      perform public.contact_unpin(sv, p_contact);
    end loop;
    for x in select y::uuid from jsonb_array_elements_text(si->'pl') y where not (si->'pl_doubt') ? y loop
      select r0.contact_email as email, coalesce(nullif(btrim(pr.address), ''), r0.address) as address into r from public.prelistings r0 left join public.properties pr on pr.id = r0.property_id where r0.id = x;
      sv := public.contact_pin((select y.id from public.person_links y where y.source = 'prelisting' and y.source_id = x));
      update public.prelistings set contact_email = v where id = x and lower(btrim(contact_email)) = m.value_norm;
      if found then cps := cps || jsonb_build_object('table', 'prelistings', 'id', x, 'field', 'contact_email', 'old', r.email, 'new', v, 'address', r.address); places := places || r.address; end if;
      perform public.contact_unpin(sv, p_contact);
    end loop;
  end if;
  if p_copies and m.kind in ('mobile', 'phone') and vn <> m.value_norm then
    for r in select * from public.contact_pp_rows(p_contact) q where btrim(q.phone) <> '' and public.crm_norm_value('phone', q.phone) = m.value_norm loop
      sv := public.contact_pin(r.link_id);
      update public.property_people set phone = v where id = r.id;
      perform public.contact_unpin(sv, p_contact);
      cps := cps || jsonb_build_object('table', 'property_people', 'id', r.id, 'field', 'phone', 'old', r.phone, 'new', v, 'address', r.address); places := places || r.address;
    end loop;
  end if;
  if jsonb_array_length(cps) > 0 then perform public.contact_keep_names(p_contact, public.contact_names_json(c)); end if;
  return jsonb_build_object('changed', true, 'before', to_jsonb(m), 'after', to_jsonb(m2), 'copies', cps, 'places', coalesce((select jsonb_agg(distinct y) from unnest(places) y), '[]'::jsonb));
end $$;

-- Remove one way to reach them, whatever its source, except a sign-in email and an email on an agreement in progress. p_copies: a
-- removed mobile or phone also comes off their current property_people rows (held on this person for the copy only). (review) A main one
-- removed: the oldest left in its group becomes the main one. Answers {before, copies, places, promoted}.
create function public.contact_method_remove(p_contact uuid, p_id uuid, p_copies boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; m public.crm_contact_methods; ag text; si jsonb; cps jsonb := '[]'::jsonb; r record; places text[] := '{}'; sv jsonb; nx uuid;
begin
  select * into c from public.crm_contacts where id = p_contact;
  select * into m from public.crm_contact_methods where id = p_id and contact_id = p_contact;
  if m.id is null then raise exception 'Not found'; end if;
  if m.kind = 'email' then
    ag := public.contact_ap_open(p_contact, m.value_norm);
    if ag is not null then raise exception '% has an agreement in progress for %. Change their email on the agreement first.', public.contact_who(c), ag; end if;
    si := public.contact_signin(p_contact, m.value_norm);
    if jsonb_array_length(si->'pp') + jsonb_array_length(si->'pl') > 0 then
      raise exception '% uses this email for their property pages. Change it to their new email instead, or take them off the property file.', public.contact_who(c);
    end if;
  end if;
  delete from public.crm_contact_methods where id = m.id;
  -- (review) the main one gone: the oldest left in its group (email; mobile and phone together; else its own kind) is the main one now
  if m.is_primary then
    select y.id into nx from public.crm_contact_methods y where y.contact_id = p_contact and (y.kind = m.kind or (m.kind in ('mobile', 'phone') and y.kind in ('mobile', 'phone')))
     order by y.created_at, y.id limit 1;
    if nx is not null and not exists (select 1 from public.crm_contact_methods y where y.contact_id = p_contact and y.is_primary
                                       and (y.kind = m.kind or (m.kind in ('mobile', 'phone') and y.kind in ('mobile', 'phone')))) then
      update public.crm_contact_methods set is_primary = true where id = nx;
    else
      nx := null;
    end if;
  end if;
  if p_copies and m.kind in ('mobile', 'phone') then
    for r in select * from public.contact_pp_rows(p_contact) q where btrim(q.phone) <> '' and public.crm_norm_value('phone', q.phone) = m.value_norm loop
      sv := public.contact_pin(r.link_id);
      update public.property_people set phone = '' where id = r.id;
      perform public.contact_unpin(sv, p_contact);
      cps := cps || jsonb_build_object('table', 'property_people', 'id', r.id, 'field', 'phone', 'old', r.phone, 'new', '', 'address', r.address); places := places || r.address;
    end loop;
  end if;
  if jsonb_array_length(cps) > 0 then perform public.contact_keep_names(p_contact, public.contact_names_json(c)); end if;
  return jsonb_build_object('before', to_jsonb(m), 'copies', cps, 'places', coalesce((select jsonb_agg(distinct y) from unnest(places) y), '[]'::jsonb), 'promoted', nx);
end $$;

-- Undo: put back each recorded copy that still holds the value the change wrote, on a row still linked to this person (held on them for
-- the copy only, as the change's own copies were). Answers the copies put back, old and new the other way round.
create function public.contact_copies_back(p_contact uuid, p_copies jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare e jsonb; done jsonb := '[]'::jsonb; x uuid; n int; nm jsonb := (select public.contact_names_json(c) from public.crm_contacts c where c.id = p_contact); sv jsonb;
begin
  for e in select * from jsonb_array_elements(coalesce(p_copies, '[]'::jsonb)) loop
    begin x := (e->>'id')::uuid; exception when others then continue; end;
    n := 0;
    if e->>'table' = 'property_people' and exists (select 1 from public.person_links where source = 'property_people' and source_id = x and contact_id = p_contact) then
      sv := public.contact_pin((select y.id from public.person_links y where y.source = 'property_people' and y.source_id = x));
      if e->>'field' = 'legal_name' then update public.property_people set legal_name = coalesce(e->>'old', '') where id = x and legal_name = e->>'new';
      elsif e->>'field' = 'pref_name' then update public.property_people set pref_name = coalesce(e->>'old', '') where id = x and pref_name = e->>'new';
      elsif e->>'field' = 'name_from' then update public.property_people set name_from = e->>'old' where id = x and name_from is not distinct from e->>'new';
      elsif e->>'field' = 'email' then update public.property_people set email = coalesce(e->>'old', '') where id = x and email = e->>'new';
      elsif e->>'field' = 'phone' then update public.property_people set phone = coalesce(e->>'old', '') where id = x and phone = e->>'new';
      end if;
      get diagnostics n = row_count;
      perform public.contact_unpin(sv, p_contact);
    elsif e->>'table' = 'prelistings' and e->>'field' = 'contact_email' and exists (select 1 from public.person_links where source = 'prelisting' and source_id = x and contact_id = p_contact) then
      sv := public.contact_pin((select y.id from public.person_links y where y.source = 'prelisting' and y.source_id = x));
      update public.prelistings set contact_email = coalesce(e->>'old', '') where id = x and contact_email = e->>'new';
      get diagnostics n = row_count;
      perform public.contact_unpin(sv, p_contact);
    end if;
    if n > 0 then done := done || (e || jsonb_build_object('old', e->'new', 'new', e->'old')); end if;
  end loop;
  if jsonb_array_length(done) > 0 then perform public.contact_keep_names(p_contact, nm); end if;
  return done;
end $$;

-- One thing a change is about: names, temperature, how_met, consent and notes are each one thing; a want is its type; ways to reach them,
-- what they own and people around them by the row
create function public.contact_change_group(p_what text, p_target uuid, p_before jsonb, p_after jsonb) returns text language sql immutable set search_path = public as $$
  select case when p_what in ('names', 'temperature', 'how_met', 'consent', 'notes') then p_what
    when p_what = 'want' then 'want:' || coalesce(p_after->>'type', p_before->>'type', '')
    when p_what like 'method%' then 'method:' || coalesce(p_target::text, '')
    when p_what like 'owns%' then 'owns:' || coalesce(p_target::text, '')
    when p_what like 'around%' then 'around:' || coalesce(p_target::text, '') end
$$;
-- an owner link in the shape an owns change keeps (its own times left out: the property file's trigger touches them)
create function public.contact_own_state(p_id uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select to_jsonb(x) - 'updated_at' from public.crm_property_links x where x.id = p_id), '{}'::jsonb)
$$;
-- the current state of what a change is about, in the shape of its after
create function public.contact_change_state(p_contact uuid, p_what text, p_target uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts;
begin
  select * into c from public.crm_contacts where id = p_contact;
  return case
    when p_what = 'names' then public.contact_names_json(c)
    when p_what = 'temperature' then jsonb_build_object('temperature', c.temperature)
    when p_what = 'how_met' then jsonb_build_object('how', c.how_met, 'on', c.met_on, 'note', c.how_met_note)
    when p_what = 'consent' then jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at)
    when p_what = 'notes' then jsonb_build_object('notes', c.notes)
    when p_what = 'want' then public.contact_want_state(p_target)
    when p_what like 'method%' then coalesce((select to_jsonb(m) from public.crm_contact_methods m where m.id = p_target and m.contact_id = p_contact), '{}'::jsonb)
    when p_what like 'owns%' then (select case when x.contact_id = p_contact then public.contact_own_state(x.id) else '{}'::jsonb end from (select p_target as id) q left join public.crm_property_links x on x.id = q.id)
    when p_what like 'around%' then coalesce((select to_jsonb(r) from public.crm_relationships r where r.id = p_target and p_contact in (r.from_contact_id, r.to_contact_id)), '{}'::jsonb)
  end;
end $$;
-- the current values still equal what the change made
create function public.contact_change_fits(ch public.crm_contact_changes) returns boolean language plpgsql stable security definer set search_path = public as $$
declare s jsonb := coalesce(public.contact_change_state(ch.contact_id, ch.what, ch.target), '{}'::jsonb); a jsonb := ch.after;
begin
  return case ch.what
    when 'method_add' then s <> '{}'::jsonb and s->>'kind' = a->>'kind' and s->>'value_norm' = a->>'value_norm'
    when 'method_edit' then s <> '{}'::jsonb and s->>'kind' = a->>'kind' and s->>'value' = a->>'value' and (s->>'label') is not distinct from (a->>'label')
    when 'method_main' then s <> '{}'::jsonb and (s->>'is_primary')::boolean
    when 'method_opt_out' then s <> '{}'::jsonb and (s->>'opted_out_at') is not distinct from (a->>'opted_out_at')
    when 'method_given' then s <> '{}'::jsonb and (s->>'got') is not distinct from (a->>'got')
    when 'method_remove' then s = '{}'::jsonb
    when 'owns_add' then s <> '{}'::jsonb and s = a
    when 'owns_remove' then s = '{}'::jsonb
    when 'around_add' then s <> '{}'::jsonb
    when 'around_remove' then s = '{}'::jsonb
    else s = a end;
end $$;
-- The newest change of its thing: not itself an undo, not undone yet, no later change of the same thing, and the current values still
-- what it made (else Undo answers "This was changed again since")
create function public.contact_change_open(p_change uuid) returns boolean language plpgsql stable security definer set search_path = public as $$
declare ch public.crm_contact_changes; g text;
begin
  select * into ch from public.crm_contact_changes where id = p_change;
  if ch.id is null or ch.undo_of is not null then return false; end if;
  if exists (select 1 from public.crm_contact_changes u where u.undo_of = ch.id) then return false; end if;
  g := public.contact_change_group(ch.what, ch.target, ch.before, ch.after);
  if exists (select 1 from public.crm_contact_changes x where x.contact_id = ch.contact_id and x.at > ch.at and x.id <> ch.id
             and public.contact_change_group(x.what, x.target, x.before, x.after) = g) then return false; end if;
  return public.contact_change_fits(ch);
end $$;
-- Undo is offered for an open change (contact_change_open) that its Undo would not refuse for (review 3): an email it gives back that is
-- on someone else's record now (contact_email_other's check, for an edit and a removal), or a legal name it empties that a row linked to
-- them would fill again once its copies are back (contact_names_apply's check); (review 4) nor for taking off people around them someone
-- archived since (agent_person_change_undo's check)
create function public.contact_change_can_undo(p_change uuid) returns boolean language plpgsql stable security definer set search_path = public as $$
declare ch public.crm_contact_changes;
begin
  if not public.contact_change_open(p_change) then return false; end if;
  select * into ch from public.crm_contact_changes where id = p_change;
  if ch.what in ('method_edit', 'method_remove') and ch.before->>'kind' = 'email'
     and lower(btrim(coalesce(ch.before->>'value', ''))) is distinct from lower(btrim(coalesce(ch.after->>'value', '')))
     and public.contact_email_holder(ch.contact_id, ch.before->>'value') is not null then return false; end if;
  if ch.what = 'names' and (ch.before->>'legal') is null and (ch.after->>'legal') is not null
     and public.contact_legal_on_file(ch.contact_id, ch.copies) is not null then return false; end if;
  -- (review 4) the other person archived since
  if ch.what = 'around_remove' and exists (select 1 from public.crm_contacts o where o.archived_at is not null and o.id <> ch.contact_id
       and o.id::text in (ch.before->>'from_contact_id', ch.before->>'to_contact_id')) then return false; end if;
  return true;
end $$;
-- The main one of its group (email; mobile and phone together; else its own kind), kept as a change. Answers the row.
create function public.contact_method_main(p_contact uuid, p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_contact_methods; m2 public.crm_contact_methods; prev uuid;
begin
  select * into m from public.crm_contact_methods where id = p_id and contact_id = p_contact;
  if m.id is null then raise exception 'Not found'; end if;
  select x.id into prev from public.crm_contact_methods x where x.contact_id = p_contact and x.is_primary and x.id <> m.id
    and (x.kind = m.kind or (m.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone'))) order by x.created_at limit 1;
  if m.is_primary and prev is null then return to_jsonb(m); end if;   -- already the main one
  update public.crm_contact_methods x set is_primary = (x.id = m.id)
   where x.contact_id = p_contact and (x.kind = m.kind or (m.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone')));
  select * into m2 from public.crm_contact_methods where id = m.id;
  perform public.contact_change_put(p_contact, 'method_main', m.id, 'Main ' || lower(public.contact_kind_word(m.kind, m.label)) || ': ' || public.contact_lbl(m.value),
    to_jsonb(m) || jsonb_build_object('was_main', prev), to_jsonb(m2));
  return to_jsonb(m2);
end $$;
-- Opted out of this one (or back in), kept as a change. Answers the row.
create function public.contact_method_optout(p_contact uuid, p_id uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_contact_methods; m2 public.crm_contact_methods;
begin
  if p_on is null then raise exception 'Say whether they opted out'; end if;
  select * into m from public.crm_contact_methods where id = p_id and contact_id = p_contact;
  if m.id is null then raise exception 'Not found'; end if;
  if (m.opted_out_at is not null) = p_on then return to_jsonb(m); end if;   -- as it is
  update public.crm_contact_methods set opted_out_at = case when p_on then now() end where id = m.id returning * into m2;
  perform public.contact_change_put(p_contact, 'method_opt_out', m.id, case when p_on then 'Opted out: ' else 'Opted back in: ' end || public.contact_kind_word(m.kind, m.label) || ' ' || public.contact_lbl(m.value),
    to_jsonb(m), to_jsonb(m2));
  return to_jsonb(m2);
end $$;

revoke all on function public.contact_bool(jsonb, text), public.contact_pin(uuid), public.contact_unpin(jsonb, uuid), public.contact_has_answers(uuid), public.contact_email_other(uuid, text),
  public.contact_method_main(uuid, uuid), public.contact_method_optout(uuid, uuid, boolean) from public, anon, authenticated;
revoke all on function public.contact_who(public.crm_contacts), public.contact_lbl(text), public.contact_day(date), public.contact_temp_word(text), public.contact_how_word(text),
  public.contact_kind_word(text, text), public.contact_names_json(public.crm_contacts), public.contact_want_state(uuid),
  public.contact_change_put(uuid, text, uuid, text, jsonb, jsonb, jsonb, uuid), public.contact_take(uuid, boolean, uuid[], uuid[], text, uuid[], uuid[]),
  public.contact_signin(uuid, text), public.contact_ap_open(uuid, text), public.contact_keep_names(uuid, jsonb), public.contact_pp_rows(uuid), public.contact_names_apply(uuid, jsonb, boolean, text, boolean),
  public.contact_names_label(jsonb, jsonb), public.contact_method_edit(uuid, uuid, text, text, boolean, boolean), public.contact_method_remove(uuid, uuid, boolean),
  public.contact_copies_back(uuid, jsonb), public.contact_change_group(text, uuid, jsonb, jsonb), public.contact_own_state(uuid), public.contact_change_state(uuid, text, uuid),
  public.contact_change_fits(public.crm_contact_changes), public.contact_change_can_undo(uuid)
  from public, anon, authenticated;
revoke all on function public.contact_email_holder(uuid, text), public.contact_legal_on_file(uuid, jsonb), public.contact_change_open(uuid) from public, anon, authenticated;   -- (review 3)

-- ── 4. agent_contact_save (live text, md5 28fd711d1a43c0c0127918aff43ef9ba; lines marked 072) ────────────────────────────────────────
-- Keeps every key it takes (name, notes, want). New, each optional and each logged as its own change when it changes something: names
-- {first, last, preferred, legal, firm} (with copies onto the property file rows linked to them), temperature, how_met {how, on, note},
-- consent {state, how, on}. With names, the single name is not used. Lead or contact is never changed here (agent_lead_connect).
CREATE OR REPLACE FUNCTION public.agent_contact_save(p_contact uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.crm_contacts; w jsonb := p->'want'; t text; pid uuid; sub text[];
  c0 public.crm_contacts; r jsonb; wb jsonb; wa jsonb; hx jsonb; v text; d date; ts timestamptz; copied jsonb := '[]'::jsonb;   -- 072
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact;   -- 072: read first, then taken with its rows without waiting (contact_take)
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if p ? 'name' and public.lead_text(p, 'name', 200) = '' then raise exception 'Add their name'; end if;
  perform public.contact_take(c.id, p ? 'names');   -- 072: the person, their ways to reach them, their own wants and (names) the file rows a copy may go to
  select * into c from public.crm_contacts where id = p_contact;   -- 072: read again once held
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;   -- 072
  c0 := c;   -- 072
  if p ? 'names' then p := p - 'name'; end if;   -- 072: the full names win over the single name
  -- 061 (T2): notes a "Same person" join made longer than the limit can always be saved again or shortened, never grown past what is stored
  if p ? 'notes' and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) > 20000 and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) <= length(coalesce(c.notes, '')) then update public.crm_contacts set notes = btrim(regexp_replace(p->>'notes', '[[:cntrl:]]', ' ', 'g')) where id = c.id; p := p - 'notes'; end if;   -- 061
  update public.crm_contacts set
    display_name = case when p ? 'name' then public.lead_text(p, 'name', 200) else display_name end,
    notes = case when p ? 'notes' then nullif(public.lead_text(p, 'notes', 20000), '') else notes end
  where id = c.id;
  -- 072: the single name, logged as a names change; then the full names (with copies onto their current property file rows)
  select * into c from public.crm_contacts where id = c.id;   -- 072
  if c.display_name is distinct from c0.display_name then   -- 072
    perform public.contact_change_put(c.id, 'names', null, public.contact_names_label(public.contact_names_json(c0), public.contact_names_json(c)), public.contact_names_json(c0), public.contact_names_json(c));   -- 072
  end if;   -- 072
  if p ? 'names' then   -- 072
    r := public.contact_names_apply(c.id, p->'names', true);   -- 072
    if (r->>'changed')::boolean then   -- 072
      perform public.contact_change_put(c.id, 'names', null, public.contact_names_label(r->'before', r->'after'), r->'before', r->'after', r->'copies');   -- 072
      copied := copied || (r->'places');   -- 072
    end if;   -- 072
  end if;   -- 072
  select * into c from public.crm_contacts where id = c.id;   -- 072
  if c.notes is distinct from c0.notes then   -- 072
    perform public.contact_change_put(c.id, 'notes', null, case when c0.notes is null then 'Notes added' when c.notes is null then 'Notes cleared' else 'Notes changed' end,   -- 072
      jsonb_build_object('notes', c0.notes), jsonb_build_object('notes', c.notes));   -- 072
  end if;   -- 072
  if jsonb_typeof(w) = 'object' then
    t := coalesce(w->>'type', '');
    if t not in ('seller', 'buyer') then raise exception 'Say whether this is what they want to sell or to buy'; end if;
    select array_agg(btrim(x)) into sub from jsonb_array_elements_text(case when jsonb_typeof(w->'suburbs') = 'array' then w->'suburbs' else '[]'::jsonb end) x where btrim(x) <> '';
    if coalesce(array_length(sub, 1), 0) > 30 then raise exception 'Too many areas'; end if;
    select id into pid from public.crm_profiles where contact_id = c.id and profile_type = t and source = 'lead' order by created_at limit 1;
    select id into pid from public.crm_profiles where contact_id = c.id and profile_type = t and source = 'lead' and lead_id is null order by created_at limit 1;   -- 061: the person's own want, never a goal's (review F4)
    wb := case when pid is null then '{}'::jsonb else public.contact_want_state(pid) end;   -- 072
    if pid is null then
      insert into public.crm_profiles (contact_id, profile_type, source, property_id) values (c.id, t, 'lead', null) returning id into pid;
    end if;
    update public.crm_profiles set
      motivation = case when t = 'seller' then nullif(public.lead_text(w, 'motivation', 1000), '') end,
      timeframe = case when t = 'seller' then nullif(public.lead_text(w, 'timeframe', 200), '') end,
      price_expectation = case when t = 'seller' and coalesce(w->>'price_expectation', '') ~ '^[0-9]{1,9}$' then (w->>'price_expectation')::numeric end,
      price_min = case when t = 'buyer' and coalesce(w->>'price_min', '') ~ '^[0-9]{1,9}$' then (w->>'price_min')::numeric end,
      price_max = case when t = 'buyer' and coalesce(w->>'price_max', '') ~ '^[0-9]{1,9}$' then (w->>'price_max')::numeric end,
      bedrooms_min = case when t = 'buyer' and coalesce(w->>'bedrooms_min', '') ~ '^[0-9]{1,2}$' then (w->>'bedrooms_min')::int end,
      suburbs = case when t = 'buyer' then coalesce(sub, '{}') else '{}' end,
      criteria = case when t = 'buyer' then jsonb_build_object('note', public.lead_text(w, 'note', 2000)) else '{}'::jsonb end,
      notes = case when t = 'seller' then nullif(public.lead_text(w, 'note', 2000), '') end,
      property_id = null
    where id = pid;
    wa := public.contact_want_state(pid);   -- 072
    if wa is distinct from wb then   -- 072
      perform public.contact_change_put(c.id, 'want', pid, case when t = 'seller' then 'What they want (selling) ' else 'What they want (buying) ' end || case when wb = '{}'::jsonb then 'added' else 'changed' end, wb, wa);   -- 072
    end if;   -- 072
  end if;
  -- 072: temperature (Tim's to set)
  if p ? 'temperature' then   -- 072
    v := coalesce(p->>'temperature', '');   -- 072
    if v not in ('dormant', 'warming', 'timeframe', 'in_transaction') then raise exception 'Choose how warm they are'; end if;   -- 072
    if v is distinct from c.temperature then   -- 072
      update public.crm_contacts set temperature = v where id = c.id;   -- 072
      perform public.contact_change_put(c.id, 'temperature', null, 'Temperature: ' || public.contact_temp_word(c.temperature) || ' to ' || public.contact_temp_word(v),   -- 072
        jsonb_build_object('temperature', c.temperature), jsonb_build_object('temperature', v));   -- 072
    end if;   -- 072
  end if;   -- 072
  -- 072: how they met {how, on, note}; how null clears all three
  if p ? 'how_met' then   -- 072
    hx := p->'how_met';   -- 072
    if jsonb_typeof(hx) is distinct from 'object' then raise exception 'Nothing to save'; end if;   -- 072
    v := nullif(coalesce(hx->>'how', ''), ''); d := null;   -- 072
    if v is not null and v not in ('door_knocking', 'open_home', 'event', 'referral', 'sales_report', 'online', 'letter', 'phone', 'other') then raise exception 'Choose how you met'; end if;   -- 072
    if v is not null and coalesce(hx->>'on', '') <> '' then   -- 072
      if coalesce(hx->>'on', '') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;   -- 072
      begin d := (hx->>'on')::date; exception when others then raise exception 'Check the date'; end;   -- 072
    end if;   -- 072
    wb := jsonb_build_object('how', c.how_met, 'on', c.met_on, 'note', c.how_met_note);   -- 072
    update public.crm_contacts set how_met = v, met_on = case when v is null then null else d end,   -- 072
      how_met_note = case when v is null then null else nullif(public.lead_text(hx, 'note', 200), '') end where id = c.id returning * into c;   -- 072
    wa := jsonb_build_object('how', c.how_met, 'on', c.met_on, 'note', c.how_met_note);   -- 072
    if wa is distinct from wb then   -- 072
      perform public.contact_change_put(c.id, 'how_met', null, 'How you met: ' || public.contact_how_word(wb->>'how') || coalesce(', ' || public.contact_day((wb->>'on')::date), '')   -- 072
        || ' to ' || public.contact_how_word(c.how_met) || coalesce(', ' || public.contact_day(c.met_on), ''), wb, wa);   -- 072
    end if;   -- 072
  end if;   -- 072
  -- 072: emails from you {state, how, on}. Nothing is sent, and nothing goes to ActivePipe or LockedOn.
  if p ? 'consent' then   -- 072
    hx := p->'consent';   -- 072
    if jsonb_typeof(hx) is distinct from 'object' then raise exception 'Nothing to save'; end if;   -- 072
    v := coalesce(hx->>'state', '');   -- 072
    if v not in ('opted_in', 'opted_out', 'unknown') then raise exception 'Choose yes, no or not asked'; end if;   -- 072
    d := (now() at time zone 'Pacific/Auckland')::date; ts := null;   -- 072
    if v <> 'unknown' and coalesce(hx->>'on', '') <> '' then   -- 072
      if coalesce(hx->>'on', '') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;   -- 072
      begin d := (hx->>'on')::date; exception when others then raise exception 'Check the date'; end;   -- 072
    end if;   -- 072
    if v <> 'unknown' then ts := (d + time '12:00') at time zone 'Pacific/Auckland'; end if;   -- 072: noon in New Zealand that day
    wb := jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at);   -- 072
    update public.crm_contacts set marketing_consent = v, consent_source = case when v = 'unknown' then null else public.lead_text(hx, 'how', 200) end,   -- 072
      consent_at = ts where id = c.id returning * into c;   -- 072
    wa := jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at);   -- 072
    if wa is distinct from wb then   -- 072
      perform public.contact_change_put(c.id, 'consent', null, 'Emails from you: ' || case wb->>'state' when 'opted_in' then 'Yes' when 'opted_out' then 'No' else 'Not asked' end   -- 072
        || ' to ' || case v when 'opted_in' then 'Yes' when 'opted_out' then 'No' else 'Not asked' end   -- 072
        || case when v <> 'unknown' then coalesce(', ' || nullif(c.consent_source, ''), '') || ', ' || public.contact_day(d) else '' end, wb, wa);   -- 072
    end if;   -- 072
  end if;   -- 072
  return (select to_jsonb(x) - 'custom' - 'external_ids' from public.crm_contacts x where x.id = c.id) || jsonb_build_object('copied_to', coalesce((select jsonb_agg(distinct y) from jsonb_array_elements_text(copied) y), '[]'::jsonb));   -- 072: and the places a copy went to
end $function$;

-- ── 5. agent_contact_method (live text, md5 57ac6169ca95aa42060c4914352d78c6; lines marked 072) ──────────────────────────────────────
-- Keeps add, given_now and remove. New: edit {id, value, label, confirm, main, opt_out} (one Save, one call: one change row for each real
-- change), main {id}, opt_out {id, on}; remove now for any source except a sign-in email or an email on an agreement in progress (a main
-- one removed hands main to the oldest left in its group). Each change keeps its own change row with the whole row.
CREATE OR REPLACE FUNCTION public.agent_contact_method(p_contact uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare mid uuid; m public.crm_contact_methods; kf boolean; fnd uuid[];
  c public.crm_contacts; m2 public.crm_contact_methods; r jsonb; isnew boolean; onv boolean; al uuid[]; rm boolean; ed jsonb; ky text;   -- 072
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  rm := coalesce(public.contact_bool(p, 'remove'), false);   -- 072 (review): a yes or no that isn't one is a plain refusal
  -- 072 (review 3): an email given to them (an add, or an edit of an email) also holds person_find's own lock for that email, so two saves
  -- of one new email onto two people can't both pass the check on someone else's record (contact_email_other)   -- 072
  if jsonb_typeof(p->'edit') = 'object' then   -- 072
    if exists (select 1 from public.crm_contact_methods y where y.id::text = p->'edit'->>'id' and y.contact_id = p_contact and y.kind = 'email') then   -- 072
      ky := lower(btrim(regexp_replace(coalesce(p->'edit'->>'value', ''), '[[:cntrl:]]', ' ', 'g')));   -- 072
    end if;   -- 072
  elsif coalesce(p->>'kind', '') = 'email' and not rm then   -- 072
    ky := lower(btrim(coalesce(p->>'value', '')));   -- 072
  end if;   -- 072
  -- 072: the person and their ways to reach them taken without waiting; with their property file rows for an edit or a removal (copies)
  perform public.contact_take(p_contact, coalesce(p ? 'edit', false) or rm, '{}'::uuid[], '{}'::uuid[], case when ky <> '' then 'lw0-person:' || ky end);   -- 072
  select * into c from public.crm_contacts where id = p_contact;   -- 072
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;   -- 072
  -- (third review) the one way a found avenue becomes given: Tim says, on that avenue, that they have given it to him now
  if coalesce(public.contact_bool(p, 'given_now'), false) then   -- 072 (review): contact_bool
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into m2 from public.crm_contact_methods where id = mid and contact_id = p_contact;   -- 072: the row before, for the change
    update public.crm_contact_methods set got = 'given' where id = mid and contact_id = p_contact and got = 'found' returning * into m;
    if m.id is null then raise exception 'Only a found way to reach them can be marked given'; end if;
    perform public.contact_change_put(p_contact, 'method_given', m.id, 'Marked given: ' || public.contact_kind_word(m.kind, m.label) || ' ' || public.contact_lbl(m.value), to_jsonb(m2), to_jsonb(m));   -- 072
    return to_jsonb(m);
  end if;
  -- 072: edit one: its value (and platform), and in the same call (review: one Save, one call) main {true} and opt_out {true|false};
  -- a sign-in email needs confirm, and then their property pages follow. needs_confirm changes nothing (main and opt_out included).   -- 072
  if jsonb_typeof(p->'edit') = 'object' then   -- 072
    ed := p->'edit';   -- 072
    begin mid := (ed->>'id')::uuid; exception when others then raise exception 'Not found'; end;   -- 072
    select * into m from public.crm_contact_methods where id = mid and contact_id = p_contact;   -- 072
    if m.id is null then raise exception 'Not found'; end if;   -- 072
    if ed ? 'opt_out' then onv := public.contact_bool(ed, 'opt_out'); if onv is null then raise exception 'Say whether they opted out'; end if; end if;   -- 072
    r := public.contact_method_edit(p_contact, mid, coalesce(ed->>'value', m.value), case when ed ? 'label' then ed->>'label' else m.label end,   -- 072
      coalesce(public.contact_bool(ed, 'confirm'), public.contact_bool(p, 'confirm'), false), true);   -- 072
    if r ? 'needs_confirm' then return r; end if;   -- 072: nothing changed
    if (r->>'changed')::boolean then   -- 072
      perform public.contact_change_put(p_contact, 'method_edit', mid, public.contact_kind_word(r->'before'->>'kind', r->'before'->>'label') || ': ' || public.contact_lbl(r->'before'->>'value')   -- 072
        || ' to ' || public.contact_lbl(r->'after'->>'value'), r->'before', r->'after', r->'copies');   -- 072
    end if;   -- 072
    if coalesce(public.contact_bool(ed, 'main'), false) then perform public.contact_method_main(p_contact, mid); end if;   -- 072
    if onv is not null then perform public.contact_method_optout(p_contact, mid, onv); end if;   -- 072
    return (select to_jsonb(x) from public.crm_contact_methods x where x.id = mid) || jsonb_build_object('copied_to', coalesce(r->'places', '[]'::jsonb), 'changed', (r->>'changed')::boolean);   -- 072
  end if;   -- 072
  -- 072: the main one of its group (email; mobile and phone together; else its own kind)
  if jsonb_typeof(p->'main') = 'object' then   -- 072
    begin mid := (p->'main'->>'id')::uuid; exception when others then raise exception 'Not found'; end;   -- 072
    return public.contact_method_main(p_contact, mid);   -- 072
  end if;   -- 072
  -- 072: opted out of this one (or back in)
  if jsonb_typeof(p->'opt_out') = 'object' then   -- 072
    begin mid := (p->'opt_out'->>'id')::uuid; exception when others then raise exception 'Not found'; end;   -- 072
    return public.contact_method_optout(p_contact, mid, public.contact_bool(p->'opt_out', 'on'));   -- 072
  end if;   -- 072
  if rm then   -- 072 (review): contact_bool
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into m from public.crm_contact_methods where id = mid and contact_id = p_contact;
    if m.id is null then raise exception 'Not found'; end if;
    -- 072: any source now (Tim, 21 December 2026, answer 4), except a sign-in email or an email on an agreement in progress; a main one
    -- removed hands main to the oldest left in its group (kept in before as promoted, for Undo)   -- 072
    r := public.contact_method_remove(p_contact, m.id, true);   -- 072
    perform public.contact_change_put(p_contact, 'method_remove', m.id, 'Removed ' || lower(public.contact_kind_word(m.kind, m.label)) || ' ' || public.contact_lbl(m.value),   -- 072
      to_jsonb(m) || jsonb_build_object('promoted', r->'promoted'), '{}'::jsonb, r->'copies');   -- 072
    return jsonb_build_object('removed', m.id, 'copied_to', coalesce(r->'places', '[]'::jsonb));   -- 072
  end if;
  -- the avenues already marked found before this call: one sent again keeps its mark, and the page says "You already have this as found"
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact and x.got = 'found');
  al := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact);   -- 072: every row before, so a new one is known
  -- 072 (review 2): an email new to them that is on someone else's record (not archived) is refused, as an edit is (lead_method itself unchanged)
  if coalesce(p->>'kind', '') = 'email' and not exists (select 1 from public.crm_contact_methods x where x.contact_id = p_contact and x.kind = 'email' and x.value_norm = lower(btrim(coalesce(p->>'value', '')))) then   -- 072
    perform public.contact_email_other(p_contact, p->>'value');   -- 072
  end if;   -- 072
  mid := public.lead_method(p_contact, coalesce(p->>'kind', ''), p->>'value', p->>'label', p->>'got', p->>'where',
    case when coalesce(p->>'on', '') ~ '^\d{4}-\d{2}-\d{2}$' then (p->>'on')::date end);
  if mid is null then raise exception 'Type it first'; end if;
  kf := mid = any(fnd);
  isnew := not (mid = any(al));   -- 072
  if isnew then   -- 072: a new way to reach them is kept as a change
    select * into m2 from public.crm_contact_methods where id = mid;   -- 072
    perform public.contact_change_put(p_contact, 'method_add', mid, 'Added ' || lower(public.contact_kind_word(m2.kind, m2.label)) || ' ' || public.contact_lbl(m2.value), '{}'::jsonb, to_jsonb(m2));   -- 072
  end if;   -- 072
  return (select to_jsonb(x) || jsonb_build_object('kept_found', coalesce(kf, false)) from public.crm_contact_methods x where x.id = mid);
end $function$;

-- ── 6. agent_contact_owns (live text, md5 4aa0d1913c0f9e8eade37101aeffc1dd; lines marked 072): unchanged, and each add or removal kept ──
CREATE OR REPLACE FUNCTION public.agent_contact_owns(p_contact uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare pid uuid; x public.crm_property_links; cur boolean := coalesce(public.contact_bool(p, 'current'), true); s date; e date; lk uuid;   -- 072 (review): contact_bool
  ob jsonb; ins boolean; ad text;   -- 072
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  if coalesce(public.contact_bool(p, 'remove'), false) then   -- 072 (review): contact_bool
    begin lk := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into x from public.crm_property_links where id = lk and contact_id = p_contact;
    if x.id is null then raise exception 'Not found'; end if;
    if x.source is distinct from 'relab_tim' then raise exception 'This link came from a property file or a lead, so it stays'; end if;
    ob := public.contact_own_state(x.id);   -- 072
    delete from public.crm_property_links where id = x.id;
    perform public.contact_change_put(p_contact, 'owns_remove', x.id, 'No longer listed as owning: ' || public.contact_lbl((select address from public.properties where id = x.property_id)), ob, '{}'::jsonb);   -- 072
    return jsonb_build_object('removed', x.id);
  end if;
  if length(public.lead_addr(p->>'address')) < 3 then raise exception 'Add the address'; end if;
  if coalesce(p->>'started_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then s := (p->>'started_on')::date; end if;
  if coalesce(p->>'ended_on', '') ~ '^\d{4}-\d{2}-\d{2}$' then e := (p->>'ended_on')::date; end if;
  if s is not null and e is not null and e < s then raise exception 'The end comes before the start'; end if;
  select q.property_id into pid from public.lead_property_for(p->>'address') q;
  if public.property_is_removed(pid) then raise exception 'That address is a property file in Removed'; end if;
  select public.contact_own_state(z.id) into ob from public.crm_property_links z where z.contact_id = p_contact and z.property_id = pid and z.role = 'owner';   -- 072: as it was
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
  values (p_contact, pid, 'owner', cur and e is null, s, case when cur and e is null then null else coalesce(e, current_date) end,
          nullif(public.lead_text(p, 'notes', 1000), ''), 'relab_tim')
  on conflict (contact_id, property_id, role) do update set
    is_current = case when y.source = 'relab_tim' then excluded.is_current else y.is_current end,
    started_on = case when y.source = 'relab_tim' then excluded.started_on else y.started_on end,
    ended_on = case when y.source = 'relab_tim' then excluded.ended_on else y.ended_on end,
    notes = case when y.source = 'relab_tim' then excluded.notes else coalesce(y.notes, excluded.notes) end
  returning id into lk;
  -- 072: kept as a change when it made the link or changed it
  if public.contact_own_state(lk) is distinct from coalesce(ob, '{}'::jsonb) then   -- 072
    select address into ad from public.properties where id = pid;   -- 072
    perform public.contact_change_put(p_contact, 'owns_add', lk, case when ob is null then 'Owns: ' else 'What they own changed: ' end || public.contact_lbl(ad), coalesce(ob, '{}'::jsonb), public.contact_own_state(lk));   -- 072
  end if;   -- 072
  return (select to_jsonb(z) from public.crm_property_links z where z.id = lk);
end $function$;

-- ── 7. lead_person_json (live text, md5 f625dbdf6e590313a3936a181e50d9c3; lines marked 072) ───────────────────────────────────────────
-- Adds the full profile: first and last name, firm, how they met, the email permission's how and when, the system origin, and per way to
-- reach them, the main mark and whether it is an email they sign in with (with the places, and answers: it reads their answers to Tim's
-- questions); and on_files, the places of the property file rows a name copy goes to.
CREATE OR REPLACE FUNCTION public.lead_person_json(p_contact uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'legal_name', c.legal_name, 'preferred_name', c.preferred_name, 'relationship', c.relationship,
    'temperature', c.temperature, 'notes', c.notes, 'last_contacted_at', c.last_contacted_at, 'marketing_consent', c.marketing_consent,
    'methods', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'kind', m.kind, 'label', m.label, 'value', m.value, 'got', m.got, 'found_where', m.found_where,
        'found_on', m.found_on, 'source', m.source, 'opted_out', m.opted_out_at is not null,   -- 072
        'is_primary', m.is_primary, 'signin', m.kind = 'email' and (jsonb_array_length(si.j->'pp') + jsonb_array_length(si.j->'pl') > 0 or ((si.j->>'answers')::boolean and m.got is distinct from 'found')),   -- 072
        'places', case when m.kind = 'email' then si.j->'places' end, 'answers', m.kind = 'email' and (si.j->>'answers')::boolean and m.got is distinct from 'found') order by m.kind, m.created_at), '[]'::jsonb)   -- 072 (review: answers)
        from public.crm_contact_methods m left join lateral (select public.contact_signin(c.id, case when m.kind = 'email' then m.value_norm end) j) si on true where m.contact_id = c.id))   -- 072
    || jsonb_build_object('first_name', c.first_name, 'last_name', c.last_name, 'organisation_name', c.organisation_name, 'how_met', c.how_met, 'met_on', c.met_on,   -- 072
      'how_met_note', c.how_met_note, 'consent_source', c.consent_source, 'consent_at', c.consent_at, 'lead_source', c.lead_source, 'display_name', c.display_name,   -- 072
      'on_files', (select coalesce(jsonb_agg(distinct q.address), '[]'::jsonb) from public.contact_pp_rows(c.id) q))   -- 072
  from public.crm_contacts c where c.id = p_contact;
$function$;

-- ── 8. agent_person_get (live text, md5 e881a3f69b829dc977bbe579ca0bda64; lines marked 072) ───────────────────────────────────────────
-- Adds typed_name (the newest sales report sign-up of theirs, first and last name as they typed them) and changes (the newest 50, each
-- with whether an undo row exists and whether it can be undone now). Around rows already carry their relationship id ('id').
CREATE OR REPLACE FUNCTION public.agent_person_get(p_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.crm_contacts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null then raise exception 'Person not found'; end if;
  return public.lead_person_json(c.id) || jsonb_build_object('archived', c.archived_at is not null,
    'around', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'as', r.relationship, 'other_id', o.id, 'other_name', o.display_name, 'from_me', r.from_contact_id = c.id) order by r.created_at), '[]'::jsonb)
        from public.crm_relationships r join public.crm_contacts o on o.id = case when r.from_contact_id = c.id then r.to_contact_id else r.from_contact_id end
       where c.id in (r.from_contact_id, r.to_contact_id) and o.archived_at is null),
    'owns', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'property_id', x.property_id, 'address', p.address, 'profile_only', p.profile_only, 'role', x.role,
        'is_current', x.is_current, 'started_on', x.started_on, 'ended_on', x.ended_on, 'notes', x.notes, 'source', x.source, 'created_at', x.created_at,
        'removed', public.property_is_removed(p.id), 'lead_id', (select l.id from public.leads l where l.property_id = p.id order by l.created_at desc limit 1),
        -- 061: their own open goal at this place, if any ("Goal"); none: "Start a lead"
        'goal_id', (select l.id from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.contact_id = c.id where l.property_id = p.id and l.status = 'open' order by l.created_at desc limit 1))
        order by x.is_current desc, x.created_at), '[]'::jsonb)
        from public.crm_property_links x join public.properties p on p.id = x.property_id where x.contact_id = c.id and x.role = 'owner' and not public.property_is_removed(p.id)),
    'wants', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe, 'price_expectation', w.price_expectation,
        'price_min', w.price_min, 'price_max', w.price_max, 'suburbs', w.suburbs, 'bedrooms_min', w.bedrooms_min, 'note', coalesce(w.criteria->>'note', w.notes), 'source', w.source)
        order by w.profile_type), '[]'::jsonb) from public.crm_profiles w where w.contact_id = c.id and w.status = 'active' and w.lead_id is null),
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = c.id)),
    'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'connected_at', l.connected_at, 'became_file_at', l.became_file_at,
        'property_id', l.property_id) order by l.created_at desc), '[]'::jsonb) from public.leads l where l.contact_id = c.id or l.told_by_contact_id = c.id),
    -- 061: their goals, every lead they are on (open first), each with its place, next step, state, their part and the others on it
    'goals', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'property_id', l.property_id, 'address', pr.address,
        'connected_at', l.connected_at, 'became_file_at', l.became_file_at, 'closed_reason', l.closed_reason, 'part', lp.part, 'connect_first', lp.connect_first, 'created_at', l.created_at,
        'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null),
        'want', public.lead_want_json(l.id),
        'others', (select coalesce(jsonb_agg(jsonb_build_object('contact_id', o.id, 'name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''), 'part', q.part, 'connect_first', q.connect_first) order by q.connect_first desc, q.created_at), '[]'::jsonb)
            from public.lead_people q join public.crm_contacts o on o.id = q.contact_id where q.lead_id = l.id and q.contact_id <> c.id))
        order by (l.status = 'open' and l.became_file_at is null) desc, l.created_at), '[]'::jsonb)
        from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.contact_id = c.id left join public.properties pr on pr.id = l.property_id),
    'archived_by_you', c.archived_by is not null,
    -- (review F1) a record joined to another person says who, and the page links there
    'joined_to', (select jsonb_build_object('id', j.id, 'name', coalesce(nullif(j.display_name, ''), j.legal_name, j.preferred_name, '')) from public.crm_contacts j where j.id::text = c.custom->>'joined_to'),   -- 072
    -- 072: what they typed on the sales report (it stays on their report), and every change kept, newest first, with Undo where it can be
    'typed_name', (select nullif(btrim(s.first_name || ' ' || s.last_name), '') from public.report_signups s where s.contact_id = c.id order by s.created_at desc limit 1),   -- 072
    'changes', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'at', x.at, 'by', x.by, 'what', x.what, 'label', x.label, 'undo_of', x.undo_of,   -- 072
        'undone', exists (select 1 from public.crm_contact_changes u where u.undo_of = x.id), 'can_undo', public.contact_change_can_undo(x.id)) order by x.at desc), '[]'::jsonb)   -- 072
        from (select * from public.crm_contact_changes y where y.contact_id = c.id order by y.at desc limit 50) x),   -- 072
    'changes_total', (select count(*) from public.crm_contact_changes y where y.contact_id = c.id));   -- 072
end $function$;

-- ── 9. agent_person_around: people around them, added or taken off from the person page ────────────────────────────────────────────
-- p.as one of partner, family, referred_by, lawyer, neighbour, friend, other; then p.contact_id (someone in People, not archived, not
-- them) or new details {name, mobile, email} (a name at least), matched as agent_lead_person matches (person_find): the same email with a
-- name that fits is that person; a doubt or a name that doesn't fit is refused, with their id in the error detail ("person:<id>"), and
-- nothing made. (review) Someone new with the very name of someone in People is refused ("There's already someone called ...", their ids
-- in the detail, "people:<id>,...") unless p.new_anyway. A new person is a lead (marketing unknown, lead_source 'tim') with the details
-- marked given. p.remove with p.id takes a relationship row this person is on off. Kept as a change (around_add, around_remove).
create function public.agent_person_around(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; a text := coalesce(p->>'as', ''); cid uuid; mb text; dbt text; dc uuid; nm text; em text; mo text; rid uuid; rr public.crm_relationships; o public.crm_contacts; who uuid;
  anyway boolean; dups uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  anyway := coalesce(public.contact_bool(p, 'new_anyway'), false);
  if coalesce(public.contact_bool(p, 'remove'), false) then
    begin rid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into rr from public.crm_relationships where id = rid and p_contact in (from_contact_id, to_contact_id);
    if rr.id is null then raise exception 'Not found'; end if;
    perform public.contact_take(p_contact, false, array[case when rr.from_contact_id = p_contact then rr.to_contact_id else rr.from_contact_id end], array[rid]);
    select * into rr from public.crm_relationships where id = rid and p_contact in (from_contact_id, to_contact_id);   -- again, once held
    if rr.id is null then raise exception 'Not found'; end if;
    select * into o from public.crm_contacts where id = case when rr.from_contact_id = p_contact then rr.to_contact_id else rr.from_contact_id end;
    delete from public.crm_relationships where id = rr.id;
    perform public.contact_change_put(p_contact, 'around_remove', rr.id, 'Taken off people around them: ' || public.contact_lbl(public.contact_who(o)) || ' (' || lower(coalesce(
      (select t from (values ('partner', 'Partner'), ('family', 'Family'), ('referred_by', 'Referred them'), ('lawyer', 'Lawyer'), ('neighbour', 'Neighbour'), ('friend', 'Friend'), ('other', 'Other')) v(k, t) where k = rr.relationship), rr.relationship)) || ')',
      to_jsonb(rr), '{}'::jsonb);
    return jsonb_build_object('removed', rr.id);
  end if;
  if a not in ('partner', 'family', 'referred_by', 'lawyer', 'neighbour', 'friend', 'other') then raise exception 'Say who they are to them'; end if;
  nm := public.lead_text(p, 'name', 200); em := lower(public.lead_text(p, 'email', 200)); mo := public.lead_text(p, 'mobile', 40);
  if nullif(p->>'contact_id', '') is not null then
    begin cid := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end;
    if cid = p_contact then raise exception 'That is the same person'; end if;
    perform public.contact_take(p_contact, false, array[cid]);
    if not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    mb := 'record';
  else
    if nm = '' then raise exception 'Add their name'; end if;
    if public.person_joint(nm) then raise exception 'One person''s name only'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if;
    -- this person, the email's matching lock (person_find's own, taken here without waiting so person_find never waits for it) and the
    -- person found, all without waiting; a person made in a try that then finds something busy goes with that try
    for i in 1 .. 8 loop
      begin
        perform 1 from public.crm_contacts where id = p_contact for no key update nowait;
        if em <> '' and not pg_try_advisory_xact_lock(hashtext('lw0-person:' || em)) then raise exception using errcode = 'lock_not_available', message = 'The email is busy'; end if;
        select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, em, null, true, 'tim') x;
        if mb <> 'new' then
          perform 1 from public.crm_contacts where id = cid for key share nowait;
          perform 1 from public.crm_contact_methods where contact_id = cid for update nowait;
          -- (once held) still not archived and still holding the email, else person_find chooses again
          if not exists (select 1 from public.crm_contacts k where k.id = cid and k.archived_at is null and exists (select 1 from public.crm_contact_methods y where y.contact_id = k.id and y.kind = 'email' and y.value_norm = em)) then
            raise exception using errcode = 'lock_not_available', message = 'They changed';
          end if;
        end if;
        exit;
      exception when lock_not_available then
        if i = 8 then raise exception 'Busy, try again'; end if;
      end;
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
    end loop;
    if cid is null then raise exception 'Add their name'; end if;
    if dbt is not null then
      who := case when mb = 'new' then coalesce(dc, cid) else cid end;
      select * into o from public.crm_contacts where id = who;
      raise exception using message = format('There''s already someone like this: %s. Choose them from People instead.', public.contact_who(o)), detail = 'person:' || who::text;
    end if;
    if cid = p_contact then raise exception 'That is the same person'; end if;
    -- (review) someone new with the very name of someone already in People (not archived): Tim chooses them, or says it is someone new
    -- anyway (p.new_anyway). Their ids in the error detail ("people:<id>,<id>"); the person made in this try is not kept.
    if mb = 'new' and not anyway then
      dups := array(select k.id from public.crm_contacts k where k.archived_at is null and k.id <> cid and k.id <> p_contact
                     and (public.norm_name(k.display_name) = public.norm_name(nm) or public.norm_name(k.legal_name) = public.norm_name(nm)) order by k.created_at, k.id limit 5);
      if coalesce(array_length(dups, 1), 0) > 0 then
        select * into o from public.crm_contacts where id = dups[1];
        raise exception using message = format('There''s already someone called %s. Choose them, or add a new person anyway.', public.contact_who(o)), detail = 'people:' || array_to_string(dups, ',');
      end if;
    end if;
    if mb = 'new' then update public.crm_contacts set relationship = 'lead' where id = cid; end if;
    if em <> '' then perform public.lead_method(cid, 'email', em, null, 'given', null, null); end if;
    if mo <> '' then perform public.lead_method(cid, 'phone', mo, null, 'given', null, null); end if;
  end if;
  if exists (select 1 from public.crm_relationships r where r.relationship = a and ((r.from_contact_id = p_contact and r.to_contact_id = cid) or (r.from_contact_id = cid and r.to_contact_id = p_contact))) then
    raise exception 'Already there';
  end if;
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship, started_on) values (p_contact, cid, a, current_date)
  on conflict (from_contact_id, to_contact_id, relationship) do nothing returning * into rr;
  if rr.id is null then raise exception 'Already there'; end if;
  select * into o from public.crm_contacts where id = cid;
  perform public.contact_change_put(p_contact, 'around_add', rr.id, 'Added to people around them: ' || public.contact_lbl(public.contact_who(o)) || ' (' || lower(coalesce(
      (select t from (values ('partner', 'Partner'), ('family', 'Family'), ('referred_by', 'Referred them'), ('lawyer', 'Lawyer'), ('neighbour', 'Neighbour'), ('friend', 'Friend'), ('other', 'Other')) v(k, t) where k = a), a)) || ')',
    '{}'::jsonb, to_jsonb(rr));
  return jsonb_build_object('id', rr.id, 'contact_id', cid, 'matched_by', mb);
end $$;

-- ── 10. agent_person_change_undo: Undo the newest change of its thing ──────────────────────────────────────────────────────────────
-- Only when it is the newest of its thing and still as it made it (contact_change_open, checked again once its rows are held); else "This
-- was changed again since. Undo the newer change first." (review) An undo itself: "An undo can't be undone. Change it again instead." It
-- puts back the before through the same checks (a sign-in email change asks to confirm again: the answer is needs_confirm and nothing
-- changes until p_confirm), puts back each recorded copy that still holds the value the change wrote (no new copies are made), and keeps
-- its own change row, undo_of set, "Undid: <the change>".
-- (review 4) Which refusals the page knows before Undo is tapped. contact_change_can_undo (the Changes fold's can_undo) is false, so no
-- Undo shows, for: an undo itself, a change already undone, one not the newest of its thing or no longer as it made it (all
-- contact_change_open); an email edit or removal whose old email someone else, not archived, has now ("That email is on <name>'s
-- record"); a names change whose Undo empties a legal name a row linked to them would fill again ("Their legal name is on ..."); taking
-- someone off people around them who is archived now ("They're archived now ..."). Only this function itself refuses, in its own words,
-- once Undo is tapped (an Undo drawn earlier can also meet any of the above): the person archived ("Person not found"); "Busy, try
-- again"; Undo of an added email that signs them in or is on an agreement in progress (contact_method_remove's words); of a removal:
-- "They already have this"; of an email edit: "This email is now used for their property pages ...", "They already have this", an
-- agreement in progress (and the sign-in question, which is a question, not a refusal); of an owner link added: "This link came from a
-- property file or a lead, so it stays"; of one taken off: "They already have this", "That address is a property file in Removed"; of
-- taking someone off people around them: "Already there".
create function public.agent_person_change_undo(p_change uuid, p_confirm boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare ch public.crm_contact_changes; c public.crm_contacts; b jsonb; s0 jsonb; s1 jsonb; r jsonb; back jsonb := '[]'::jsonb; pp uuid[] := '{}'; pl uuid[] := '{}'; e jsonb; x uuid;
  oth uuid[] := '{}'; rels uuid[] := '{}'; m public.crm_contact_methods; prev uuid; nid uuid; rr public.crm_relationships; lk public.crm_property_links; si jsonb;
  ky text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into ch from public.crm_contact_changes where id = p_change;
  if ch.id is null then raise exception 'Not found'; end if;
  if ch.undo_of is not null then raise exception 'An undo can''t be undone. Change it again instead.'; end if;   -- (review)
  select * into c from public.crm_contacts where id = ch.contact_id;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  b := ch.before;
  for e in select * from jsonb_array_elements(ch.copies) loop
    begin x := (e->>'id')::uuid; exception when others then continue; end;
    if e->>'table' = 'property_people' then pp := pp || x; elsif e->>'table' = 'prelistings' then pl := pl || x; end if;
  end loop;
  if ch.what like 'around%' then
    rels := array[ch.target];
    oth := array(select y from (select (coalesce(b, '{}'::jsonb) || ch.after)->>'from_contact_id' y union select (coalesce(b, '{}'::jsonb) || ch.after)->>'to_contact_id') q where y is not null and y <> c.id::text)::uuid[];
  end if;
  -- (review 3) an email given back (the Undo of a removal or an edit) holds person_find's own lock for it too, as agent_contact_method does
  if ch.what in ('method_remove', 'method_edit') and coalesce(b->>'kind', '') = 'email' and btrim(coalesce(b->>'value', '')) <> '' then ky := 'lw0-person:' || lower(btrim(b->>'value')); end if;
  perform public.contact_take(c.id, true, oth, rels, ky, pp, pl);
  -- (review 3) open (contact_change_open): an Undo refused for its own reason below says that reason, not "changed again since"
  if not public.contact_change_open(ch.id) then raise exception 'This was changed again since. Undo the newer change first.'; end if;
  s0 := public.contact_change_state(c.id, ch.what, ch.target);
  if ch.what = 'names' then
    back := public.contact_copies_back(c.id, ch.copies);
    r := public.contact_names_apply(c.id, jsonb_build_object('first', b->>'first', 'last', b->>'last', 'preferred', b->>'preferred', 'legal', b->>'legal', 'firm', b->>'firm'), false, coalesce(b->>'display_name', ''), true);
  elsif ch.what = 'temperature' then
    update public.crm_contacts set temperature = b->>'temperature' where id = c.id;
  elsif ch.what = 'how_met' then
    update public.crm_contacts set how_met = b->>'how', met_on = (b->>'on')::date, how_met_note = b->>'note' where id = c.id;
  elsif ch.what = 'consent' then
    update public.crm_contacts set marketing_consent = coalesce(b->>'state', 'unknown'), consent_source = b->>'how', consent_at = (b->>'at')::timestamptz where id = c.id;
  elsif ch.what = 'notes' then
    update public.crm_contacts set notes = b->>'notes' where id = c.id;
  elsif ch.what = 'want' then
    update public.crm_profiles set motivation = b->>'motivation', timeframe = b->>'timeframe', price_expectation = (b->>'price_expectation')::numeric,
      price_min = (b->>'price_min')::numeric, price_max = (b->>'price_max')::numeric, bedrooms_min = (b->>'bedrooms_min')::int,
      suburbs = coalesce(array(select jsonb_array_elements_text(case when jsonb_typeof(b->'suburbs') = 'array' then b->'suburbs' else '[]'::jsonb end)), '{}'),
      criteria = coalesce(b->'criteria', '{}'::jsonb), notes = b->>'notes'
     where id = ch.target and contact_id = c.id and lead_id is null;
  elsif ch.what = 'method_add' then
    r := public.contact_method_remove(c.id, ch.target, false);
  elsif ch.what = 'method_remove' then
    if exists (select 1 from public.crm_contact_methods y where y.id = ch.target) or exists (select 1 from public.crm_contact_methods y where y.contact_id = c.id and y.kind = b->>'kind' and y.value_norm = b->>'value_norm') then
      raise exception 'They already have this';
    end if;
    -- (review 2) an email put back is checked as an edit is: refused when someone else (not archived) has it on their record now
    if b->>'kind' = 'email' then perform public.contact_email_other(c.id, b->>'value_norm'); end if;
    insert into public.crm_contact_methods select * from jsonb_populate_record(null::public.crm_contact_methods, b);
    -- (review) never two main ones in a group: the one the removal made main gives it back when it is the only other main one; otherwise
    -- the one put back is not the main one
    if coalesce((b->>'is_primary')::boolean, false) and exists (select 1 from public.crm_contact_methods y where y.contact_id = c.id and y.id <> ch.target and y.is_primary
         and (y.kind = b->>'kind' or (b->>'kind' in ('mobile', 'phone') and y.kind in ('mobile', 'phone')))) then
      if not exists (select 1 from public.crm_contact_methods y where y.contact_id = c.id and y.id <> ch.target and y.is_primary and y.id::text is distinct from b->>'promoted'
           and (y.kind = b->>'kind' or (b->>'kind' in ('mobile', 'phone') and y.kind in ('mobile', 'phone')))) then
        update public.crm_contact_methods set is_primary = false where contact_id = c.id and id::text = b->>'promoted';
      else
        update public.crm_contact_methods set is_primary = false where id = ch.target;
      end if;
    end if;
    back := public.contact_copies_back(c.id, ch.copies);
  elsif ch.what = 'method_edit' then
    -- (review) an email now on a property file row or open prelisting that this change didn't write there (the file gave it to them since,
    -- or it had no copies): Undo would leave that row with this email while the person goes back to the old one, and the next save of the
    -- file would move the row off them. Refused; Tim changes it there, or edits it here.
    select * into m from public.crm_contact_methods where id = ch.target and contact_id = c.id;
    if m.kind = 'email' and m.value_norm is distinct from lower(btrim(coalesce(b->>'value', ''))) then
      si := public.contact_signin(c.id, m.value_norm);
      if exists (select 1 from jsonb_array_elements_text(si->'pp') y where not exists (select 1 from jsonb_array_elements(ch.copies) cp where cp->>'table' = 'property_people' and cp->>'field' = 'email' and cp->>'id' = y))
         or exists (select 1 from jsonb_array_elements_text(si->'pl') y where not exists (select 1 from jsonb_array_elements(ch.copies) cp where cp->>'table' = 'prelistings' and cp->>'field' = 'contact_email' and cp->>'id' = y)) then
        raise exception 'This email is now used for their property pages. Change it there, or edit it here instead of undoing.';
      end if;
    end if;
    r := public.contact_method_edit(c.id, ch.target, b->>'value', b->>'label', p_confirm, false);
    if r ? 'needs_confirm' then return r; end if;
    back := public.contact_copies_back(c.id, ch.copies);
  elsif ch.what = 'method_main' then
    select * into m from public.crm_contact_methods where id = ch.target;
    prev := null;
    if nullif(b->>'was_main', '') is not null then
      select y.id into prev from public.crm_contact_methods y where y.id::text = b->>'was_main' and y.contact_id = c.id;
    end if;
    update public.crm_contact_methods y set is_primary = case when prev is null then (case when y.id = m.id then false else y.is_primary end) else (y.id = prev) end
     where y.contact_id = c.id and (y.kind = m.kind or (m.kind in ('mobile', 'phone') and y.kind in ('mobile', 'phone')));
  elsif ch.what = 'method_opt_out' then
    update public.crm_contact_methods set opted_out_at = (b->>'opted_out_at')::timestamptz where id = ch.target and contact_id = c.id;
  elsif ch.what = 'method_given' then
    update public.crm_contact_methods set got = b->>'got', found_where = b->>'found_where', found_on = (b->>'found_on')::date where id = ch.target and contact_id = c.id;
  elsif ch.what = 'owns_add' then
    select * into lk from public.crm_property_links where id = ch.target and contact_id = c.id;
    if b = '{}'::jsonb then
      if lk.source is distinct from 'relab_tim' then raise exception 'This link came from a property file or a lead, so it stays'; end if;
      delete from public.crm_property_links where id = lk.id;
    else
      update public.crm_property_links set is_current = (b->>'is_current')::boolean, started_on = (b->>'started_on')::date, ended_on = (b->>'ended_on')::date, notes = b->>'notes' where id = lk.id;
    end if;
  elsif ch.what = 'owns_remove' then
    if exists (select 1 from public.crm_property_links y where y.id = ch.target or (y.contact_id = c.id and y.property_id::text = b->>'property_id' and y.role = b->>'role')) then raise exception 'They already have this'; end if;
    if public.property_is_removed((b->>'property_id')::uuid) then raise exception 'That address is a property file in Removed'; end if;
    insert into public.crm_property_links select * from jsonb_populate_record(null::public.crm_property_links, b || jsonb_build_object('updated_at', now()));
  elsif ch.what = 'around_add' then
    delete from public.crm_relationships where id = ch.target;
  elsif ch.what = 'around_remove' then
    -- (review 2) the other person archived since: not put back around them (the page lists only people not archived)
    if exists (select 1 from public.crm_contacts o where o.id = any (oth) and o.archived_at is not null) then
      raise exception 'They''re archived now. Bring them back from People''s Archived fold first.';
    end if;
    if exists (select 1 from public.crm_relationships y where y.id = ch.target or (y.relationship = b->>'relationship' and ((y.from_contact_id::text = b->>'from_contact_id' and y.to_contact_id::text = b->>'to_contact_id')
               or (y.from_contact_id::text = b->>'to_contact_id' and y.to_contact_id::text = b->>'from_contact_id')))) then raise exception 'Already there'; end if;
    insert into public.crm_relationships select * from jsonb_populate_record(null::public.crm_relationships, b);
  end if;
  s1 := public.contact_change_state(c.id, ch.what, ch.target);
  nid := public.contact_change_put(c.id, ch.what, ch.target, 'Undid: ' || ch.label, coalesce(s0, '{}'::jsonb), coalesce(s1, '{}'::jsonb), back, ch.id);
  return jsonb_build_object('ok', true, 'id', nid, 'copied_back', coalesce((select jsonb_agg(distinct y->>'address') from jsonb_array_elements(back) y), '[]'::jsonb));
end $$;

-- ── 11. agent_person_pick: "Someone in People" for people around them (review) ───────────────────────────────────────────────────────
-- Read only. Up to 20 people in People, not archived, of every kind (leads, contacts, vendors, buyers, lawyers, offer signers), whose name
-- shown, legal name or the name they like to be called holds the typed words (any case). Names that start with them first.
create function public.agent_person_pick(p_q text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := left(lower(btrim(regexp_replace(regexp_replace(coalesce(p_q, ''), '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g'))), 100);
  if t = '' then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'legal_name', q.legal_name, 'preferred_name', q.preferred_name, 'relationship', q.relationship) order by q.o1, q.o2, q.id)
    from (select k.id, public.contact_who(k) as name, k.legal_name, k.preferred_name, k.relationship,
                 (strpos(lower(public.contact_who(k)), t) <> 1) as o1, lower(public.contact_who(k)) as o2
            from public.crm_contacts k
           where k.archived_at is null
             and (strpos(lower(coalesce(k.display_name, '')), t) > 0 or strpos(lower(coalesce(k.legal_name, '')), t) > 0 or strpos(lower(coalesce(k.preferred_name, '')), t) > 0)
           order by 6, 7, k.id limit 20) q), '[]'::jsonb);
end $$;

-- ── 12. Grants: Tim's functions open to signed-in users only (each checks is_agent first); the replaced ones keep theirs ──────────────
revoke all on function public.agent_person_around(uuid, jsonb), public.agent_person_change_undo(uuid, boolean), public.agent_person_pick(text) from public, anon;
grant execute on function public.agent_person_around(uuid, jsonb), public.agent_person_change_undo(uuid, boolean), public.agent_person_pick(text) to authenticated;
