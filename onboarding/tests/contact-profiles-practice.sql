-- Rollback test for migration 072 (Contact profiles: every contact fully editable, every change kept with Undo).
-- Run with onboarding/tests/contact-profiles-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no table, column, check, function, policy or row.
-- Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 071 applied first (on live it is; on the local stand-in: tests/sales-texts-standin.sql's chain to 071, then
-- tests/contact-profiles-standin.sql).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (names
-- Rbsomething, emails at example.com, addresses "RB n Rbtest Street, Rbvale", numbers 021 000 00xx), all undone by the final raise.
-- Nothing is emailed or texted (no function here sends anything). It prints counts and true/false only: never a name, number, address
-- or email from a real row. Applying 072 inside it takes crm_contacts' lock (columns added), so on live it is run at a quiet time.
-- Lock behaviour between sessions is proved by tests/contact-profiles-race.js (two real sessions); here, only that the statements are
-- written that way.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; n int; n2 int; x text; d text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-cp-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  guard_before text; trg_before text; pol_before text; contacts_before text; methods_before text; pp_before text; pl_before text; ap_before text; sig_before text;
  fns_before text; acl_before jsonb := '{}'::jsonb; was jsonb := '{"agent_contact_save":"65f2ffd74ad9e62ee612e122ae641ebb","agent_contact_method":"789ccfbccd161cc9c139d1b3ffb289f1","agent_contact_owns":"a75ad39e6541a47baae20fda58a5a86b","agent_person_get":"35e24fb9f6020a7c9a853a6c05cf1361","lead_person_json":"36f6b239e57d385d9592434f0671ea2c"}';
  fnn text; b0 text;
  -- every function 072 makes, by name (review: named exactly, so live's own contact_send and contact_mark_emailed stay in the checks)
  newfns text[] := array['contact_who', 'contact_lbl', 'contact_day', 'contact_temp_word', 'contact_how_word', 'contact_kind_word', 'contact_names_json', 'contact_want_state',
    'contact_change_put', 'contact_bool', 'contact_pin', 'contact_unpin', 'contact_has_answers', 'contact_email_other', 'contact_take', 'contact_signin', 'contact_ap_open', 'contact_pp_rows',
    'contact_keep_names', 'contact_names_apply', 'contact_names_label', 'contact_method_edit', 'contact_method_remove', 'contact_copies_back', 'contact_change_group',
    'contact_own_state', 'contact_change_state', 'contact_change_fits', 'contact_change_can_undo', 'contact_method_main', 'contact_method_optout',
    'contact_email_holder', 'contact_legal_on_file', 'contact_change_open'];
  tims text[] := array['agent_person_around', 'agent_person_change_undo', 'agent_person_pick'];
  p1 uuid; p2 uuid; pp1 uuid; pl1 uuid; av uuid; a1 uuid; a2 uuid; ap1 uuid; ap2 uuid; s_ uuid; ann uuid; olive uuid; lee uuid; mid uuid; mob uuid; em2 uuid; web uuid;
  ch uuid; ch2 uuid; ch3 uuid; rid uuid; nid uuid; lk uuid; c_n int; ap1_row text; sig_n int;
  tia uuid; jay uuid; vic uuid; wes uuid; xan uuid; pp6 uuid; pp7 uuid; pp8 uuid; pl6 uuid; em_t uuid; k0 text; addr6 text := 'RB 6 Rbtest Street, Rbvale'; addr7 text := 'RB 7 Rbtest Street, Rbvale'; addr8 text := 'RB 8 Rbtest Street, Rbvale';
  bea uuid; dee uuid; eli uuid; fay uuid; yan uuid; pp9 uuid; pp10 uuid; pp11 uuid; pp12 uuid; pp13 uuid; mb10 text;
  ll1 uuid; lana uuid; a3 uuid; ap3 uuid; hal uuid; gus uuid; pp14 uuid; zed uuid;   -- review 4
  a4 uuid; ap4 uuid; ike uuid; p4 uuid;   -- review 5
  pp1_mb text; pl1_mb text; tom uuid; pp3 uuid; una uuid; pp4 uuid; tom_link text; e1 uuid; e2 uuid; e3 uuid; soc uuid; zara uuid;
  addr1 text := 'RB 1 Rbtest Street, Rbvale'; addr2 text := 'RB 2 Rbtest Street, Rbvale';
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null or to_regclass('public.appraisal_snapshots') is null or to_regclass('public.lead_people') is null then
    raise exception 'STOPPED: 061, 068 or the sent appraisals (037) are not here, so 072 was not run';
  end if;
  if to_regclass('public.crm_contact_changes') is not null then raise exception 'STOPPED: 072 is already applied here'; end if;
  -- ── before 072 ──
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc, coalesce(p.proacl::text, '') into b0, x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    acl_before := acl_before || jsonb_build_object(fnn, x);
    if md5(b0) <> was->>fnn then out := out || upper(fnn) || ' HERE IS NOT THE LIVE BODY 072 WAS WRITTEN FROM; '; end if;
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'lead_person_json');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into contacts_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into methods_before from public.crm_contact_methods q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into pp_before from public.property_people q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into pl_before from public.prelistings q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ap_before from public.agreement_people q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;

  execute $mig$alter table public.crm_contacts add column how_met text, add column met_on date, add column how_met_note text;
alter table public.crm_contacts add constraint crm_contacts_how_met_check
  check (how_met is null or how_met in ('door_knocking', 'open_home', 'event', 'referral', 'sales_report', 'online', 'letter', 'phone', 'other'));
alter table public.crm_contacts add constraint crm_contacts_how_met_note_check check (how_met_note is null or length(how_met_note) <= 200);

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

create function public.contact_who(c public.crm_contacts) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), ''), 'This person')
$$;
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
create function public.contact_names_json(c public.crm_contacts) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('first', c.first_name, 'last', c.last_name, 'preferred', c.preferred_name, 'legal', c.legal_name, 'firm', c.organisation_name, 'display_name', c.display_name)
$$;
create function public.contact_want_state(p_id uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('id', w.id, 'contact_id', w.contact_id, 'lead_id', w.lead_id, 'type', w.profile_type, 'motivation', w.motivation, 'timeframe', w.timeframe,
      'price_expectation', w.price_expectation, 'price_min', w.price_min, 'price_max', w.price_max, 'bedrooms_min', w.bedrooms_min, 'suburbs', to_jsonb(w.suburbs),
      'criteria', w.criteria, 'notes', w.notes) from public.crm_profiles w where w.id = p_id), '{}'::jsonb)
$$;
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
create function public.contact_bool(p jsonb, k text) returns boolean language plpgsql immutable security definer set search_path = public as $$
begin
  if jsonb_typeof(p) is distinct from 'object' or coalesce(jsonb_typeof(p->k), 'null') = 'null' then return null; end if;
  begin
    return (p->>k)::boolean;
  exception when others then
    raise exception 'Something in that request wasn''t right';
  end;
end $$;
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
create function public.contact_has_answers(p_contact uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.qa_answers a where a.contact_id = p_contact)
$$;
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

create function public.contact_ap_open(p_contact uuid, p_email text) returns text language sql stable security definer set search_path = public as $$
  select coalesce(nullif(btrim(pr.address), ''), 'their property') from public.agreement_people ap join public.agreements a on a.id = ap.agreement_id left join public.properties pr on pr.id = a.property_id
   where btrim(coalesce(p_email, '')) <> '' and a.status not in ('countersigned', 'ended', 'cancelled') and ap.signed_at is null and lower(btrim(ap.email)) = lower(btrim(p_email))
     and (ap.contact_id = p_contact or exists (select 1 from public.person_links x where x.source = 'agreement_people' and x.source_id = ap.id and x.contact_id = p_contact))
   order by a.created_at limit 1
$$;

create function public.contact_pp_rows(p_contact uuid) returns table (id uuid, link_id uuid, legal_name text, pref_name text, name_from text, email text, phone text, address text)
language sql stable security definer set search_path = public as $$
  select r.id, x.id, r.legal_name, r.pref_name, r.name_from, r.email, r.phone, coalesce(nullif(btrim(pr.address), ''), 'their property')
    from public.person_links x join public.property_people r on r.id = x.source_id join public.properties pr on pr.id = r.property_id
   where x.source = 'property_people' and x.contact_id = p_contact and r.role <> 'former' and not public.property_is_removed(r.property_id)
     and not (x.doubt is not null and x.resolved_at is null)
   order by pr.address, r.position, r.id
$$;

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

create function public.contact_keep_names(p_contact uuid, p_names jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  update public.crm_contacts set legal_name = p_names->>'legal', preferred_name = p_names->>'preferred', display_name = coalesce(p_names->>'display_name', display_name)
   where id = p_contact and (legal_name is distinct from p_names->>'legal' or preferred_name is distinct from p_names->>'preferred' or display_name is distinct from coalesce(p_names->>'display_name', display_name));
end $$;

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
  if (b->>'legal') is not null and (a->>'legal') is null then
    wh := public.contact_legal_on_file(p_contact);
    if wh is not null then raise exception 'Their legal name is on %. Change it to the right name instead of clearing it.', wh; end if;
  end if;
  if p_copies and ((a->>'legal') is distinct from (b->>'legal') or (a->>'preferred') is distinct from (b->>'preferred')) then
    for r in select * from public.contact_pp_rows(p_contact) loop
      nl := case when (a->>'legal') is distinct from (b->>'legal') and a->>'legal' is not null and r.legal_name is distinct from a->>'legal' then a->>'legal' end;
      np := case when (a->>'preferred') is distinct from (b->>'preferred') and r.pref_name is distinct from coalesce(a->>'preferred', '') then coalesce(a->>'preferred', '') end;
      if nl is null and np is null then continue; end if;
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

create function public.contact_names_label(b jsonb, a jsonb) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(concat_ws('; ',
    case when (a->>'display_name') is distinct from (b->>'display_name') then 'Name: ' || public.contact_lbl(b->>'display_name') || ' to ' || public.contact_lbl(a->>'display_name') end,
    case when (a->>'display_name') is not distinct from (b->>'display_name') and ((a->>'first') is distinct from (b->>'first') or (a->>'last') is distinct from (b->>'last'))
      then 'First and last name: ' || public.contact_lbl(concat_ws(' / ', b->>'first', b->>'last')) || ' to ' || public.contact_lbl(concat_ws(' / ', a->>'first', a->>'last')) end,
    case when (a->>'preferred') is distinct from (b->>'preferred') then 'Likes to be called: ' || public.contact_lbl(b->>'preferred') || ' to ' || public.contact_lbl(a->>'preferred') end,
    case when (a->>'legal') is distinct from (b->>'legal') then 'Legal name: ' || public.contact_lbl(b->>'legal') || ' to ' || public.contact_lbl(a->>'legal') end,
    case when (a->>'firm') is distinct from (b->>'firm') then 'Firm: ' || public.contact_lbl(b->>'firm') || ' to ' || public.contact_lbl(a->>'firm') end), ''), 'Names changed')
$$;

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

create function public.contact_change_group(p_what text, p_target uuid, p_before jsonb, p_after jsonb) returns text language sql immutable set search_path = public as $$
  select case when p_what in ('names', 'temperature', 'how_met', 'consent', 'notes') then p_what
    when p_what = 'want' then 'want:' || coalesce(p_after->>'type', p_before->>'type', '')
    when p_what like 'method%' then 'method:' || coalesce(p_target::text, '')
    when p_what like 'owns%' then 'owns:' || coalesce(p_target::text, '')
    when p_what like 'around%' then 'around:' || coalesce(p_target::text, '') end
$$;
create function public.contact_own_state(p_id uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select to_jsonb(x) - 'updated_at' from public.crm_property_links x where x.id = p_id), '{}'::jsonb)
$$;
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
  if ch.what = 'around_remove' and exists (select 1 from public.crm_contacts o where o.archived_at is not null and o.id <> ch.contact_id
       and o.id::text in (ch.before->>'from_contact_id', ch.before->>'to_contact_id')) then return false; end if;
  return true;
end $$;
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
  if p ? 'notes' and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) > 20000 and length(btrim(regexp_replace(coalesce(p->>'notes', ''), '[[:cntrl:]]', ' ', 'g'))) <= length(coalesce(c.notes, '')) then update public.crm_contacts set notes = btrim(regexp_replace(p->>'notes', '[[:cntrl:]]', ' ', 'g')) where id = c.id; p := p - 'notes'; end if;   -- 061
  update public.crm_contacts set
    display_name = case when p ? 'name' then public.lead_text(p, 'name', 200) else display_name end,
    notes = case when p ? 'notes' then nullif(public.lead_text(p, 'notes', 20000), '') else notes end
  where id = c.id;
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
  if p ? 'temperature' then   -- 072
    v := coalesce(p->>'temperature', '');   -- 072
    if v not in ('dormant', 'warming', 'timeframe', 'in_transaction') then raise exception 'Choose how warm they are'; end if;   -- 072
    if v is distinct from c.temperature then   -- 072
      update public.crm_contacts set temperature = v where id = c.id;   -- 072
      perform public.contact_change_put(c.id, 'temperature', null, 'Temperature: ' || public.contact_temp_word(c.temperature) || ' to ' || public.contact_temp_word(v),   -- 072
        jsonb_build_object('temperature', c.temperature), jsonb_build_object('temperature', v));   -- 072
    end if;   -- 072
  end if;   -- 072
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
  if jsonb_typeof(p->'edit') = 'object' then   -- 072
    if exists (select 1 from public.crm_contact_methods y where y.id::text = p->'edit'->>'id' and y.contact_id = p_contact and y.kind = 'email') then   -- 072
      ky := lower(btrim(regexp_replace(coalesce(p->'edit'->>'value', ''), '[[:cntrl:]]', ' ', 'g')));   -- 072
    end if;   -- 072
  elsif coalesce(p->>'kind', '') = 'email' and not rm then   -- 072
    ky := lower(btrim(coalesce(p->>'value', '')));   -- 072
  end if;   -- 072
  perform public.contact_take(p_contact, coalesce(p ? 'edit', false) or rm, '{}'::uuid[], '{}'::uuid[], case when ky <> '' then 'lw0-person:' || ky end);   -- 072
  select * into c from public.crm_contacts where id = p_contact;   -- 072
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;   -- 072
  if coalesce(public.contact_bool(p, 'given_now'), false) then   -- 072 (review): contact_bool
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into m2 from public.crm_contact_methods where id = mid and contact_id = p_contact;   -- 072: the row before, for the change
    update public.crm_contact_methods set got = 'given' where id = mid and contact_id = p_contact and got = 'found' returning * into m;
    if m.id is null then raise exception 'Only a found way to reach them can be marked given'; end if;
    perform public.contact_change_put(p_contact, 'method_given', m.id, 'Marked given: ' || public.contact_kind_word(m.kind, m.label) || ' ' || public.contact_lbl(m.value), to_jsonb(m2), to_jsonb(m));   -- 072
    return to_jsonb(m);
  end if;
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
  if jsonb_typeof(p->'main') = 'object' then   -- 072
    begin mid := (p->'main'->>'id')::uuid; exception when others then raise exception 'Not found'; end;   -- 072
    return public.contact_method_main(p_contact, mid);   -- 072
  end if;   -- 072
  if jsonb_typeof(p->'opt_out') = 'object' then   -- 072
    begin mid := (p->'opt_out'->>'id')::uuid; exception when others then raise exception 'Not found'; end;   -- 072
    return public.contact_method_optout(p_contact, mid, public.contact_bool(p->'opt_out', 'on'));   -- 072
  end if;   -- 072
  if rm then   -- 072 (review): contact_bool
    begin mid := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    select * into m from public.crm_contact_methods where id = mid and contact_id = p_contact;
    if m.id is null then raise exception 'Not found'; end if;
    r := public.contact_method_remove(p_contact, m.id, true);   -- 072
    perform public.contact_change_put(p_contact, 'method_remove', m.id, 'Removed ' || lower(public.contact_kind_word(m.kind, m.label)) || ' ' || public.contact_lbl(m.value),   -- 072
      to_jsonb(m) || jsonb_build_object('promoted', r->'promoted'), '{}'::jsonb, r->'copies');   -- 072
    return jsonb_build_object('removed', m.id, 'copied_to', coalesce(r->'places', '[]'::jsonb));   -- 072
  end if;
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact and x.got = 'found');
  al := array(select x.id from public.crm_contact_methods x where x.contact_id = p_contact);   -- 072: every row before, so a new one is known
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
  if public.contact_own_state(lk) is distinct from coalesce(ob, '{}'::jsonb) then   -- 072
    select address into ad from public.properties where id = pid;   -- 072
    perform public.contact_change_put(p_contact, 'owns_add', lk, case when ob is null then 'Owns: ' else 'What they own changed: ' end || public.contact_lbl(ad), coalesce(ob, '{}'::jsonb), public.contact_own_state(lk));   -- 072
  end if;   -- 072
  return (select to_jsonb(z) from public.crm_property_links z where z.id = lk);
end $function$;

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
    'goals', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'place', l.place, 'status', l.status, 'property_id', l.property_id, 'address', pr.address,
        'connected_at', l.connected_at, 'became_file_at', l.became_file_at, 'closed_reason', l.closed_reason, 'part', lp.part, 'connect_first', lp.connect_first, 'created_at', l.created_at,
        'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null),
        'want', public.lead_want_json(l.id),
        'others', (select coalesce(jsonb_agg(jsonb_build_object('contact_id', o.id, 'name', coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''), 'part', q.part, 'connect_first', q.connect_first) order by q.connect_first desc, q.created_at), '[]'::jsonb)
            from public.lead_people q join public.crm_contacts o on o.id = q.contact_id where q.lead_id = l.id and q.contact_id <> c.id))
        order by (l.status = 'open' and l.became_file_at is null) desc, l.created_at), '[]'::jsonb)
        from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.contact_id = c.id left join public.properties pr on pr.id = l.property_id),
    'archived_by_you', c.archived_by is not null,
    'joined_to', (select jsonb_build_object('id', j.id, 'name', coalesce(nullif(j.display_name, ''), j.legal_name, j.preferred_name, '')) from public.crm_contacts j where j.id::text = c.custom->>'joined_to'),   -- 072
    'typed_name', (select nullif(btrim(s.first_name || ' ' || s.last_name), '') from public.report_signups s where s.contact_id = c.id order by s.created_at desc limit 1),   -- 072
    'changes', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'at', x.at, 'by', x.by, 'what', x.what, 'label', x.label, 'undo_of', x.undo_of,   -- 072
        'undone', exists (select 1 from public.crm_contact_changes u where u.undo_of = x.id), 'can_undo', public.contact_change_can_undo(x.id)) order by x.at desc), '[]'::jsonb)   -- 072
        from (select * from public.crm_contact_changes y where y.contact_id = c.id order by y.at desc limit 50) x),   -- 072
    'changes_total', (select count(*) from public.crm_contact_changes y where y.contact_id = c.id));   -- 072
end $function$;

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
    for i in 1 .. 8 loop
      begin
        perform 1 from public.crm_contacts where id = p_contact for no key update nowait;
        if em <> '' and not pg_try_advisory_xact_lock(hashtext('lw0-person:' || em)) then raise exception using errcode = 'lock_not_available', message = 'The email is busy'; end if;
        select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, em, null, true, 'tim') x;
        if mb <> 'new' then
          perform 1 from public.crm_contacts where id = cid for key share nowait;
          perform 1 from public.crm_contact_methods where contact_id = cid for update nowait;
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
  if ch.what in ('method_remove', 'method_edit') and coalesce(b->>'kind', '') = 'email' and btrim(coalesce(b->>'value', '')) <> '' then ky := 'lw0-person:' || lower(btrim(b->>'value')); end if;
  perform public.contact_take(c.id, true, oth, rels, ky, pp, pl);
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
    if b->>'kind' = 'email' then perform public.contact_email_other(c.id, b->>'value_norm'); end if;
    insert into public.crm_contact_methods select * from jsonb_populate_record(null::public.crm_contact_methods, b);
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

revoke all on function public.agent_person_around(uuid, jsonb), public.agent_person_change_undo(uuid, boolean), public.agent_person_pick(text) from public, anon;
grant execute on function public.agent_person_around(uuid, jsonb), public.agent_person_change_undo(uuid, boolean), public.agent_person_pick(text) to authenticated;$mig$;

  -- ── applying 072 changes nothing stored, and no other function, trigger or policy ──
  -- the three new columns are null on every row, so a row's json only gains them
  select md5(coalesce(string_agg((to_jsonb(q) - 'how_met' - 'met_on' - 'how_met_note')::text, '|' order by q.id), '')) into x from public.crm_contacts q;
  out := out || case when x = contacts_before then 'no person changed; ' else 'A PERSON CHANGED; ' end;
  out := out || 'every person''s how they met is empty: ' || (not exists (select 1 from public.crm_contacts where how_met is not null or met_on is not null or how_met_note is not null)) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.crm_contact_methods q;
  out := out || case when x = methods_before then 'no way to reach anyone changed; ' else 'A METHOD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.property_people q;
  out := out || case when x = pp_before then 'no property file person changed; ' else 'A PROPERTY_PEOPLE ROW CHANGED; ' end;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'lead_person_json')
     and not (p.proname = any (newfns || tims));
  out := out || case when x = fns_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || 'the functions 072 makes are exactly the ones named, none was here before: ' || ((select array_agg(distinct p.proname::text order by p.proname::text) from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = any (newfns || tims)) = (select array_agg(fx order by fx) from unnest(newfns || tims) fx)
    and not exists (select 1 from unnest(string_to_array(fns_before, ',')) f where split_part(f, ':', 1) = any (newfns || tims))) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger
   where not tgisinternal and tgrelid <> 'public.crm_contact_changes'::regclass;
  out := out || case when x = trg_before then 'no other trigger changed (the signed-record guards among them); ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename <> 'crm_contact_changes';
  out := out || case when x = pol_before then 'no other policy changed; ' else 'A POLICY CHANGED; ' end;
  for fnn in select jsonb_object_keys(was) loop
    select coalesce(p.proacl::text, '') into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    if x is distinct from acl_before->>fnn then out := out || upper(fnn) || ' GRANTS CHANGED; '; end if;
    if not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn and p.prosecdef and 'search_path=public' = any (p.proconfig)) then out := out || upper(fnn) || ' NOT DEFINER WITH SEARCH PATH; '; end if;
  end loop;
  out := out || 'the replaced functions keep their grants, security and search path; ';

  -- ── the log: Tim reads it, nobody writes it directly, rows never change ──
  out := out || 'the change log: row security on: ' || (select relrowsecurity from pg_class where oid = 'public.crm_contact_changes'::regclass)
    || ', agent read policy: ' || exists (select 1 from pg_policies where tablename = 'crm_contact_changes' and cmd = 'SELECT' and qual like '%is_agent()%')
    || ', no other policy: ' || ((select count(*) from pg_policies where tablename = 'crm_contact_changes') = 1)
    || ', signed-in may read: ' || has_table_privilege('authenticated', 'public.crm_contact_changes', 'SELECT')
    || ', may not write: ' || (not (has_table_privilege('authenticated', 'public.crm_contact_changes', 'INSERT') or has_table_privilege('authenticated', 'public.crm_contact_changes', 'UPDATE')
         or has_table_privilege('authenticated', 'public.crm_contact_changes', 'DELETE') or has_table_privilege('authenticated', 'public.crm_contact_changes', 'TRUNCATE')))
    || ', anon nothing: ' || (not (has_table_privilege('anon', 'public.crm_contact_changes', 'SELECT') or has_table_privilege('anon', 'public.crm_contact_changes', 'INSERT')
         or has_table_privilege('anon', 'public.crm_contact_changes', 'UPDATE') or has_table_privilege('anon', 'public.crm_contact_changes', 'DELETE') or has_table_privilege('anon', 'public.crm_contact_changes', 'TRUNCATE'))) || '; ';
  out := out || 'Tim''s new functions open to signed-in users only: ' || ((select bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims))
    and not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims) and a.grantee = 0)) || '; ';
  out := out || 'the helpers open to no one: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (newfns)
    and (has_function_privilege('authenticated', p.oid, 'EXECUTE') or has_function_privilege('anon', p.oid, 'EXECUTE')))) || '; ';
  out := out || 'every new function a definer with search path public: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname = any (newfns || tims) and p.prolang <> (select oid from pg_language where lanname = 'sql') and not (p.prosecdef and 'search_path=public' = any (p.proconfig)))) || '; ';
  out := out || 'locks taken without waiting, retried, then busy (as 068): ' || ((select prosrc ~ 'nowait' and prosrc ~ 'lock_not_available' and prosrc ~ '1 \.\. 8' and prosrc ~ 'pg_sleep' and prosrc ~ 'Busy, try again'
      and prosrc ~ 'ids2 is distinct from ids' from pg_proc where proname = 'contact_take')
    and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_contact_save') and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_contact_method')
    and (select prosrc ~ 'contact_take' and prosrc ~ 'pg_try_advisory_xact_lock' and prosrc ~ 'nowait' from pg_proc where proname = 'agent_person_around')
    and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_person_change_undo')) || '; ';

  -- ── invented people and files ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values (addr1) returning id into p1;
  insert into public.properties (address) values (addr2) returning id into p2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (p1, 1, 'Samuel Rbritchie', 'Sam', 'rb-cp-sam@example.com', '021 000 0001', 'owner') returning id into pp1;
  select contact_id into s_ from public.person_links where source = 'property_people' and source_id = pp1;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values (addr1, 'Sam Rbritchie', 'rb-cp-sam@example.com', p1) returning id into pl1;
  perform set_config('app.appraisal_send', 'on', true);   -- live's guard marks an appraisal sent only by sending it (as the other rollback tests do)
  insert into public.appraisal_views (property_id, title, address, status) values (p1, 'Market appraisal', addr1, 'sent') returning id into av;
  perform set_config('app.appraisal_send', '', true);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256)
  values (av, av, p1, 1, '{}', '[{"email":"rb-cp-sam@example.com","name":"Sam"}]', 'rb-cp', repeat('a', 64));
  insert into public.agreements (property_id, address, status) values (p1, addr1, 'countersigned') returning id into a1;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone, signed_at) values (a1, 1, 'Samuel Rbritchie', 'rb-cp-sam@example.com', '021 000 0001', now()) returning id into ap1;
  insert into public.agreements (property_id, address, status) values (p2, addr2, 'sent') returning id into a2;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone) values (a2, 1, 'Ann Rbagree', 'rb-cp-ann@example.com', '021 000 0009') returning id into ap2;
  select contact_id into ann from public.person_links where source = 'agreement_people' and source_id = ap2;
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent) values ('person', 'Olive Rbother', 'Olive Rbother', 'lead', 'unknown') returning id into olive;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (olive, 'email', 'rb-cp-olive@example.com', true, 'lead', 'given');
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Lee Rblead', 'lead', 'unknown', 'lead') returning id into lee;
  insert into public.report_signups (token_hash, first_name, last_name, email, via, net_hash, contact_id) values (repeat('d', 64), 'Sammy', 'Rbritchie', 'rb-cp-sammy@example.com', 'online', repeat('e', 64), s_);
  select to_jsonb(q)::text into ap1_row from public.agreement_people q where q.id = ap1;
  select count(*) into sig_n from public.signatures;
  out := out || 'set-up: the file''s owner is one person, on the prelisting too, Ann on an agreement in progress: ' || ((s_ is not null and ann is not null and ann <> s_
    and (select contact_id from public.person_links where source = 'prelisting' and source_id = pl1) = s_)) || '; ';
  select matched_by into pp1_mb from public.person_links where source = 'property_people' and source_id = pp1;
  select matched_by into pl1_mb from public.person_links where source = 'prelisting' and source_id = pl1;
  out := out || 'set-up: neither link is Tim''s own say: ' || (pp1_mb <> 'tim' and pl1_mb <> 'tim') || '; ';
  select id into mob from public.crm_contact_methods where contact_id = s_ and kind = 'mobile';
  select id into mid from public.crm_contact_methods where contact_id = s_ and kind = 'email';

  -- ── reads: the full profile ──
  j := public.agent_person_get(s_);
  out := out || 'agent_person_get: the new facts: ' || ((j ? 'first_name' and j ? 'last_name' and j ? 'organisation_name' and j ? 'how_met' and j ? 'met_on' and j ? 'how_met_note'
    and j ? 'consent_source' and j ? 'consent_at' and j->>'lead_source' = 'property_people' and j->>'typed_name' = 'Sammy Rbritchie' and jsonb_typeof(j->'changes') = 'array'
    and (j->>'changes_total')::int = 0 and j->'on_files' = jsonb_build_array(addr1))) || '; ';
  out := out || 'a sign-in email is marked with its places; the mobile is not: ' || ((select bool_and(case when m->>'kind' = 'email' then (m->>'signin')::boolean and m->'places' = jsonb_build_array(addr1) and (m->>'is_primary')::boolean
      else not (m->>'signin')::boolean end) from jsonb_array_elements(j->'methods') m)) || '; ';
  j := public.lead_person_json(ann);
  out := out || 'lead_person_json carries the same: ' || ((j ? 'first_name' and j ? 'consent_at' and j ? 'on_files' and (j->'methods'->0) ? 'is_primary' and (j->'methods'->0) ? 'signin')) || '; ';

  -- ── names (with copies onto the property file only) ──
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":""}}');
  out := out || 'names saved, the name shown is first and last: ' || ((select display_name = 'Samuel Rbritchie' and first_name = 'Samuel' and last_name = 'Rbritchie' and preferred_name = 'Sammy'
      and legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)) || '; ';
  out := out || 'copied to the property file (legal name from tim, name to call them), the row still theirs and its link''s match as it was: ' || ((select legal_name = 'Samuel James Rbritchie' and name_from = 'tim' and pref_name = 'Sammy'
      and contact_id = s_ from public.property_people where id = pp1)
    and (select matched_by = pp1_mb and contact_id = s_ from public.person_links where source = 'property_people' and source_id = pp1)
    and j->'copied_to' = jsonb_build_array(addr1)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' order by at desc limit 1;
  out := out || 'one names change with its copies and words: ' || ((select count(*) = 1 and bool_and(label like 'Name: Sam to Samuel Rbritchie;%Likes to be called: Sam to Sammy;%Legal name: Samuel Rbritchie to Samuel James Rbritchie%'
      and jsonb_array_length(copies) = 3 and copies @> jsonb_build_array(jsonb_build_object('field', 'legal_name', 'old', 'Samuel Rbritchie', 'new', 'Samuel James Rbritchie', 'address', addr1))
      and before->>'display_name' = 'Sam' and after->>'display_name' = 'Samuel Rbritchie' and by <> '') from public.crm_contact_changes where contact_id = s_)) || '; ';
  out := out || 'never written: the signed agreement person, the prelisting''s name, what they typed on the report: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row
    and (select contact_name from public.prelistings where id = pl1) = 'Sam Rbritchie' and exists (select 1 from public.report_signups where contact_id = s_ and first_name = 'Sammy'))) || '; ';
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":"Sam","last":"Rbritchie","legal":"Sam and Ann Rbritchie"}}'); ok := false; exception when others then ok := sqlerrm = 'One person''s name only'; end;
  out := out || 'a legal name of two people refused: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":" ","last":"","legal":"Samuel James Rbritchie"}}'); ok := false; exception when others then ok := sqlerrm = 'Add their name'; end;
  out := out || 'no first or last name refused: ' || (ok) || '; ';
  -- (review 3) emptying the legal name of someone on a property file is refused (the file's next save would fill it again)
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"","firm":"Rbfirm Law"}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for ' || addr1 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: an emptied legal name refused while they are on a property file, nothing changed: ' || (ok and (select legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)
    and (select legal_name = 'Samuel James Rbritchie' from public.property_people where id = pp1) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":"Rbfirm Law"}}');
  out := out || 'a firm alone: no copies: ' || ((select organisation_name = 'Rbfirm Law' from public.crm_contacts where id = s_) and j->'copied_to' = '[]'::jsonb) || '; ';
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":"Rbfirm Law"}}');
  out := out || 'the same names again keep no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'names') = 2)) || '; ';
  j := public.agent_contact_save(lee, '{"name":"Lee Rblead-Smith"}');
  out := out || 'the single name still works, kept as a names change: ' || ((select display_name = 'Lee Rblead-Smith' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'names' and label = 'Name: Lee Rblead to Lee Rblead-Smith')) || '; ';

  -- ── temperature, how they met, emails from you, notes, wants ──
  ok := true; begin perform public.agent_contact_save(lee, '{"temperature":"hot"}'); ok := false; exception when others then ok := sqlerrm = 'Choose how warm they are'; end;
  out := out || 'temperature only the four: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"warming"}');
  out := out || 'temperature kept: ' || ((select temperature = 'warming' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'temperature' and label = 'Temperature: Dormant to Warming')) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"warming"}');
  out := out || 'unchanged temperature keeps no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'temperature') = 1)) || '; ';
  perform public.agent_contact_save(lee, '{"how_met":{"how":"open_home","on":"2026-12-03","note":"Sunday open home"}}');
  out := out || 'how they met: ' || ((select how_met = 'open_home' and met_on = '2026-12-03' and how_met_note = 'Sunday open home' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'how_met' and label = 'How you met: Not noted to Open home, 3 Dec 2026')) || '; ';
  ok := true; begin perform public.agent_contact_save(lee, '{"how_met":{"how":"pigeon"}}'); ok := false; exception when others then ok := sqlerrm = 'Choose how you met'; end;
  out := out || 'how they met only from the list: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(lee, jsonb_build_object('how_met', jsonb_build_object('how', 'event', 'note', repeat('x', 201)))); ok := false; exception when others then ok := sqlerrm like 'That is too long%'; end;
  out := out || 'a long note refused: ' || (ok) || '; ';
  ok := true; begin update public.crm_contacts set how_met = 'pigeon' where id = lee; ok := false; exception when check_violation then ok := true; end;
  out := out || 'the column check holds: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"how_met":{"how":null}}');
  out := out || 'cleared: all three empty: ' || ((select how_met is null and met_on is null and how_met_note is null from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"opted_in","how":"said yes on the phone","on":"2026-12-20"}}');
  out := out || 'emails from you yes, at noon NZ that day: ' || ((select marketing_consent = 'opted_in' and consent_source = 'said yes on the phone' and consent_at = '2026-12-20 12:00:00+13' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'consent' and label = 'Emails from you: Not asked to Yes, said yes on the phone, 20 Dec 2026')) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"opted_out","how":""}}');
  out := out || 'no, today by default: ' || ((select marketing_consent = 'opted_out' and consent_source = '' and (consent_at at time zone 'Pacific/Auckland')::date = (now() at time zone 'Pacific/Auckland')::date from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"unknown","how":"x","on":"2026-12-01"}}');
  out := out || 'not asked clears how and when: ' || ((select marketing_consent = 'unknown' and consent_source is null and consent_at is null from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"notes":"Met at the gate"}');
  perform public.agent_contact_save(lee, '{"notes":"Met at the gate"}');
  out := out || 'notes kept once: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'notes' and label = 'Notes added' and after->>'notes' = 'Met at the gate') = 1)) || '; ';
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"650000","suburbs":["Rbvale"]}}');
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"650000","suburbs":["Rbvale"]}}');
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"700000","suburbs":["Rbvale"]}}');
  out := out || 'wants kept, each change once: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'want') = 2)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'want' and label = 'What they want (buying) changed' and before->>'price_max' = '650000' and after->>'price_max' = '700000')) || '; ';
  out := out || 'nothing here changes lead or contact: ' || ((select relationship = 'lead' from public.crm_contacts where id = lee)) || '; ';

  -- ── ways to reach them ──
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mob, 'value', '021 000 0002')));
  out := out || 'a mobile from the property file fixed on the person, and on the file: ' || ((select value = '021 000 0002' and source = 'property_people' and kind = 'mobile' from public.crm_contact_methods where id = mob)
    and (select phone = '021 000 0002' and contact_id = s_ from public.property_people where id = pp1) and j->'copied_to' = jsonb_build_array(addr1)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mob and label = 'Mobile: 021 000 0001 to 021 000 0002'
      and copies @> jsonb_build_array(jsonb_build_object('table', 'property_people', 'field', 'phone', 'old', '021 000 0001', 'new', '021 000 0002')))) || '; ';
  out := out || 'still one mobile on them (the file''s trigger added no other): ' || (((select count(*) from public.crm_contact_methods where contact_id = s_ and kind in ('mobile', 'phone')) = 1)) || '; ';
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mob, 'value', '03 000 0003')));
  out := out || 'a mobile changed to a landline becomes a phone: ' || ((select kind = 'phone' from public.crm_contact_methods where id = mob)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'not-an-email'))); ok := false; exception when others then ok := sqlerrm = 'Check the email address'; end;
  out := out || 'an email checked: ' || (ok) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'RB-CP-Sam.New@Example.com')));
  out := out || 'a sign-in email asks first, with the place and the sent appraisal, and nothing changes: ' || ((j->>'needs_confirm' = 'signin' and j->'places' = jsonb_build_array(addr1) and (j->>'sent_appraisal')::boolean
    and (select value = 'rb-cp-sam@example.com' from public.crm_contact_methods where id = mid) and (select email = 'rb-cp-sam@example.com' from public.property_people where id = pp1)
    and (select count(*) from public.crm_contact_changes) = c_n)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-olive@example.com', 'confirm', true))); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Olive Rbother''s record' and d = 'person:' || olive::text; end;
  out := out || 'an email on another person''s record refused, with their id: ' || (ok) || '; ';
  -- qa_mine before: the old email reads their answers
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', agent, true);
  update public.crm_contacts set legal_name = null where id = s_;   -- (review 3) as someone whose legal name isn't known yet; put back below
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'RB-CP-Sam.New@Example.com', 'confirm', true)));
  out := out || 'confirmed: the email changes (lower case), on the file and the open prelisting; after the copy each link''s match is what it was: ' || ((select value = 'rb-cp-sam.new@example.com' and source = 'property_people' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-sam.new@example.com' and contact_id = s_ from public.property_people where id = pp1)
    and (select contact_email = 'rb-cp-sam.new@example.com' and contact_name = 'Sam Rbritchie' from public.prelistings where id = pl1)
    and (select matched_by = pl1_mb and contact_id = s_ from public.person_links where source = 'prelisting' and source_id = pl1)
    and (select matched_by = pp1_mb and contact_id = s_ from public.person_links where source = 'property_people' and source_id = pp1)
    and ((select count(*) from public.crm_contact_methods where contact_id = s_ and kind = 'email') = 1)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mid and jsonb_array_length(copies) = 2)) || '; ';
  out := out || 'the copies onto the file never filled an empty legal name (the file''s trigger fills an empty one): ' || (select legal_name is null and display_name = 'Samuel Rbritchie' and preferred_name = 'Sammy' from public.crm_contacts where id = s_) || '; ';
  update public.crm_contacts set legal_name = 'Samuel James Rbritchie' where id = s_;
  out := out || 'the signed agreement person and the sealed appraisal unchanged: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row
    and exists (select 1 from public.appraisal_snapshots where appraisal_id = av and recipients->0->>'email' = 'rb-cp-sam@example.com'))) || '; ';
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam.new@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := ok and public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := ok and not public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'qa_mine follows the email: the new one reads their answers, the old one no longer: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', mid)); ok := false; exception when others then ok := sqlerrm = 'Samuel Rbritchie uses this email for their property pages. Change it to their new email instead, or take them off the property file.'; end;
  out := out || 'a sign-in email can''t be removed: ' || (ok) || '; ';
  select id into x from public.crm_contact_methods where contact_id = ann and kind = 'email';
  ok := true; begin perform public.agent_contact_method(ann, jsonb_build_object('edit', jsonb_build_object('id', x::uuid, 'value', 'rb-cp-ann2@example.com', 'confirm', true))); ok := false; exception when others then ok := sqlerrm = 'Ann Rbagree has an agreement in progress for ' || addr2 || '. Change their email on the agreement first.'; end;
  ok := ok and true; begin perform public.agent_contact_method(ann, jsonb_build_object('remove', true, 'id', x::uuid)); ok := false; exception when others then ok := ok and sqlerrm like 'Ann Rbagree has an agreement in progress for %'; end;
  out := out || 'an email on an agreement in progress: change and removal refused: ' || (ok) || '; ';
  j := public.agent_contact_method(s_, '{"kind":"email","value":"rb-cp-sam.work@example.com","got":"given"}');
  em2 := (j->>'id')::uuid;
  out := out || 'a new way kept as a change: ' || (exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_add' and target = em2 and label = 'Added email rb-cp-sam.work@example.com')) || '; ';
  j := public.agent_contact_method(s_, '{"kind":"email","value":"rb-cp-sam.work@example.com","got":"given"}');
  out := out || 'the same again keeps no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'method_add') = 1)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', em2, 'value', 'rb-cp-sam.new@example.com'))); ok := false; exception when others then ok := sqlerrm = 'They already have this'; end;
  out := out || 'one they already have refused: ' || (ok) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('main', jsonb_build_object('id', em2)));
  out := out || 'main moves within its group: ' || ((select is_primary from public.crm_contact_methods where id = em2) and not (select is_primary from public.crm_contact_methods where id = mid)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_main' and target = em2 and before->>'was_main' = mid::text)) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('opt_out', jsonb_build_object('id', em2, 'on', true)));
  out := out || 'opted out: ' || ((select opted_out_at is not null from public.crm_contact_methods where id = em2)) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('opt_out', jsonb_build_object('id', em2, 'on', false)));
  out := out || 'back in, each kept: ' || ((select opted_out_at is null from public.crm_contact_methods where id = em2) and ((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'method_opt_out') = 2)) || '; ';
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (s_, 'website', 'rbtest.example.com', true, 'lawyer_link') returning id into web;
  perform public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', web));
  out := out || 'one from a lawyer link can be removed now: ' || (not exists (select 1 from public.crm_contact_methods where id = web)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = web and before->>'source' = 'lawyer_link')) || '; ';
  j := public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', mob));
  out := out || 'a removed phone comes off the file too: ' || ((select phone = '' and contact_id = s_ from public.property_people where id = pp1) and j->'copied_to' = jsonb_build_array(addr1)) || '; ';
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, found_where, found_on) values (lee, 'mobile', '021 000 0011', true, 'lead', 'found', 'Rbtest page', '2026-12-01') returning id into x;
  perform public.agent_contact_method(lee, jsonb_build_object('given_now', true, 'id', x::uuid));
  out := out || 'given now kept: ' || (exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'method_given' and before->>'got' = 'found' and after->>'got' = 'given')) || '; ';

  -- ── what they own ──
  j := public.agent_contact_owns(lee, '{"address":"RB 3 Rbtest Street, Rbvale"}');
  lk := (j->>'id')::uuid;
  out := out || 'an owner link added and kept: ' || (exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'owns_add' and target = lk and before = '{}'::jsonb and label = 'Owns: RB 3 Rbtest Street, Rbvale')) || '; ';

  -- ── people around them ──
  j := public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', lee));
  rid := (j->>'id')::uuid;
  out := out || 'someone in People added around them: ' || (exists (select 1 from public.crm_relationships where id = rid and from_contact_id = s_ and to_contact_id = lee and relationship = 'partner')
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'around_add' and target = rid and label = 'Added to people around them: Lee Rblead-Smith (partner)')) || '; ';
  ok := true; begin perform public.agent_person_around(lee, jsonb_build_object('as', 'partner', 'contact_id', s_)); ok := false; exception when others then ok := sqlerrm = 'Already there'; end;
  out := out || 'the same pair again (either way) is already there: ' || (ok) || '; ';
  ok := true; begin perform public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', s_)); ok := false; exception when others then ok := sqlerrm = 'That is the same person'; end;
  out := out || 'not themselves: ' || (ok) || '; ';
  n := (select count(*) from public.crm_contacts);
  j := public.agent_person_around(s_, '{"as":"family","name":"Rita Rbritchie","mobile":"021 000 0012"}');
  out := out || 'someone new: a lead of Tim''s, details given: ' || ((select relationship = 'lead' and lead_source = 'tim' and marketing_consent = 'unknown' and display_name = 'Rita Rbritchie' from public.crm_contacts where id = (j->>'contact_id')::uuid)
    and exists (select 1 from public.crm_contact_methods where contact_id = (j->>'contact_id')::uuid and kind = 'mobile' and got = 'given') and j->>'matched_by' = 'new') || '; ';
  j := public.agent_person_around(lee, '{"as":"friend","name":"Olive Rbother","email":"rb-cp-olive@example.com"}');
  out := out || 'the same email with a name that fits is that person: ' || ((j->>'contact_id' = olive::text and j->>'matched_by' = 'email')) || '; ';
  n := (select count(*) from public.crm_contacts);
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"Zed Rbstranger","email":"rb-cp-olive@example.com"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'There''s already someone like this: Olive Rbother. Choose them from People instead.' and d = 'person:' || olive::text; end;
  out := out || 'a name that doesn''t fit is refused, with their id, and no one is made: ' || (ok and (select count(*) from public.crm_contacts) = n) || '; ';
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"Ann and Bob Rbtwo"}'); ok := false; exception when others then ok := sqlerrm = 'One person''s name only'; end;
  out := out || 'two people in one name refused: ' || (ok) || '; ';
  j := public.agent_person_get(s_);
  out := out || 'around rows carry their relationship id: ' || (exists (select 1 from jsonb_array_elements(j->'around') r where r->>'id' = rid::text and r->>'other_id' = lee::text)) || '; ';

  -- ── Undo ──
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature';
  out := out || 'the newest temperature change can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  j := public.agent_person_change_undo(ch);
  out := out || 'undone: back to dormant, an undo row with its words: ' || ((select temperature = 'dormant' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where id = (j->>'id')::uuid and undo_of = ch and label = 'Undid: Temperature: Dormant to Warming' and what = 'temperature')) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  ok := ok and not public.contact_change_can_undo((j->>'id')::uuid);
  out := out || 'not twice, and an undo is not undone: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"timeframe"}');
  perform public.agent_contact_save(lee, '{"temperature":"in_transaction"}');
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature' and after->>'temperature' = 'timeframe';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  out := out || 'an older change of the same thing refused: ' || (ok and not public.contact_change_can_undo(ch)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature' and after->>'temperature' = 'in_transaction';
  update public.crm_contacts set temperature = 'warming' where id = lee;
  out := out || 'changed since by anything else: not offered: ' || (not public.contact_change_can_undo(ch)) || '; ';
  -- names with copies
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' and jsonb_array_length(copies) = 3;
  select id into ch2 from public.crm_contact_changes where contact_id = s_ and what = 'names' and jsonb_array_length(copies) = 0 and undo_of is null order by at desc limit 1;
  out := out || 'only the newest names change is offered: ' || ((not public.contact_change_can_undo(ch) and public.contact_change_can_undo(ch2))) || '; ';
  perform public.agent_person_change_undo(ch2);
  out := out || 'the names put back: ' || ((select legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)) || '; ';
  -- an undo row is a later change of names: the first names change stays not offered (the newest of its thing only)
  out := out || 'the first names change still not offered: ' || (not public.contact_change_can_undo(ch)) || '; ';
  -- the email change: Undo asks again, then puts the file and the prelisting back
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mid;
  -- the main and opt-out changes on another email don't touch this one's thing; its after still holds
  out := out || 'the email change can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_person_change_undo(ch);
  out := out || 'its Undo asks first and changes nothing: ' || ((j->>'needs_confirm' = 'signin' and j->'places' = jsonb_build_array(addr1)
    and (select count(*) from public.crm_contact_changes) = c_n and (select email = 'rb-cp-sam.new@example.com' from public.property_people where id = pp1))) || '; ';
  j := public.agent_person_change_undo(ch, true);
  out := out || 'confirmed: the email, the file and the prelisting back as they were: ' || ((select value = 'rb-cp-sam@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-sam@example.com' from public.property_people where id = pp1) and (select contact_email = 'rb-cp-sam@example.com' from public.prelistings where id = pl1)
    and exists (select 1 from public.crm_contact_changes where undo_of = ch and jsonb_array_length(copies) = 2) and j->'copied_back' = jsonb_build_array(addr1)) || '; ';
  -- removing the phone: Undo puts the row back as it was (id, kind, source), and the file's phone
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = mob;
  perform public.agent_person_change_undo(ch);
  out := out || 'a removal undone: the row back with its source, the file''s phone back: ' || ((select kind = 'phone' and value = '03 000 0003' and source = 'property_people' from public.crm_contact_methods where id = mob)
    and (select phone = '03 000 0003' from public.property_people where id = pp1)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mob and after->>'value' = '03 000 0003';
  out := out || 'the edit before that removal is not offered (the removal and its undo came after): ' || (not public.contact_change_can_undo(ch)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_add' and target = em2;
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  out := out || 'adding an email whose main and opt-out came after: refused: ' || (ok) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_main' and target = em2;
  ok := not public.contact_change_can_undo(ch);
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_opt_out' and target = em2 order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'the newest opt-out change undone: ' || (ok and (select opted_out_at is not null from public.crm_contact_methods where id = em2)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = web;
  perform public.agent_person_change_undo(ch);
  out := out || 'the lawyer link''s website back with its source: ' || (exists (select 1 from public.crm_contact_methods where id = web and source = 'lawyer_link' and value = 'rbtest.example.com')) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_given';
  perform public.agent_person_change_undo(ch);
  out := out || 'given now undone: found again, with where and when: ' || (exists (select 1 from public.crm_contact_methods where contact_id = lee and kind = 'mobile' and got = 'found' and found_where = 'Rbtest page' and found_on = '2026-12-01')) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'around_add' and target = rid;
  perform public.agent_person_change_undo(ch);
  out := out || 'someone added around them, undone: ' || (not exists (select 1 from public.crm_relationships where id = rid)) || '; ';
  j := public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', lee));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(s_, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'around_remove' and target = rid;
  out := out || 'taken off, kept: ' || ((ch is not null and not exists (select 1 from public.crm_relationships where id = rid))) || '; ';
  perform public.agent_person_change_undo(ch);
  out := out || 'taken off, undone: back: ' || (exists (select 1 from public.crm_relationships where id = rid and from_contact_id = s_ and to_contact_id = lee)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'owns_add' and target = lk;
  perform public.agent_person_change_undo(ch);
  out := out || 'an owner link added, undone: ' || (not exists (select 1 from public.crm_property_links where id = lk)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'want' order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'a want undone: ' || (exists (select 1 from public.crm_profiles where contact_id = lee and lead_id is null and profile_type = 'buyer' and price_max = 650000)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'notes';
  perform public.agent_person_change_undo(ch);
  out := out || 'notes undone: ' || ((select notes is null from public.crm_contacts where id = lee)) || '; ';
  -- the first names change, with copies: its copies go back only where they still hold what it wrote
  perform public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel Rbritchie Senior","firm":""}}');
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' order by at desc limit 1;
  update public.property_people set pref_name = 'Sambo' where id = pp1;   -- the file changed by hand since
  j := public.agent_person_change_undo(ch);
  out := out || 'names undone: the person back; on the file the legal name back, the name changed since stays: ' || ((select legal_name = 'Samuel James Rbritchie' from public.crm_contacts where id = s_)
    and (select legal_name = 'Samuel James Rbritchie' and pref_name = 'Sambo' and contact_id = s_ from public.property_people where id = pp1)) || '; ';
  j := public.agent_person_get(s_);
  out := out || 'agent_person_get lists the changes, newest first, undone and undo rows marked: ' || ((jsonb_array_length(j->'changes') = (j->>'changes_total')::int
    and (j->'changes'->0->>'undo_of') is not null and exists (select 1 from jsonb_array_elements(j->'changes') c where (c->>'undone')::boolean and not (c->>'can_undo')::boolean)
    and (select bool_and((c->>'at')::timestamptz >= (j->'changes'->(i::int)->>'at')::timestamptz) from jsonb_array_elements(j->'changes') with ordinality q(c, i) where i < jsonb_array_length(j->'changes')))) || '; ';

  -- ── review fixes (21 December 2026) ──
  -- 1. Tim's say is for the copy only: a file row reused for someone else later moves to them
  insert into public.properties (address) values ('RB 4 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Tom Rbtwo', '', 'rb-cp-tom@example.com', '021 000 0021', 'owner') returning id into pp3;
  select contact_id, matched_by || '|' || coalesce(doubt, '') into tom, tom_link from public.person_links where source = 'property_people' and source_id = pp3;
  j := public.agent_contact_save(tom, '{"names":{"first":"Tom","last":"Rbtwo","legal":"Thomas Rbtwo","preferred":"Tommy"}}');
  out := out || 'a name fix copied to the file, the link''s match and doubt as they were: ' || ((select legal_name = 'Thomas Rbtwo' and pref_name = 'Tommy' from public.property_people where id = pp3)
    and (select contact_id = tom and matched_by || '|' || coalesce(doubt, '') = tom_link and matched_by <> 'tim' from public.person_links where source = 'property_people' and source_id = pp3)) || '; ';
  update public.property_people set legal_name = 'Zara Rbstranger', pref_name = '', email = 'rb-cp-zara@example.com', phone = '021 000 0022' where id = pp3;   -- the file page reuses the row
  select contact_id into zara from public.person_links where source = 'property_people' and source_id = pp3;
  perform set_config('request.jwt.claims', '{"email":"rb-cp-zara@example.com","sub":"55555555-5555-5555-5555-555555555555","role":"authenticated"}', true);
  ok := not public.qa_mine('first_visit', null, tom);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'a file row reused for another person after a name fix moves to that person (the stranger''s email not on Tom, and reads nothing of his): ' || (zara is not null and zara <> tom and ok
    and not exists (select 1 from public.crm_contact_methods where contact_id = tom and value_norm = 'rb-cp-zara@example.com')
    and (select legal_name = 'Thomas Rbtwo' from public.crm_contacts where id = tom)) || '; ';
  -- 5. a link waiting on "Same person?" gets no copy, and is not offered as a place a name goes to
  insert into public.properties (address) values ('RB 5 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Una Rbfour', 'rb-cp-una@example.com', '021 000 0031', 'owner') returning id into pp4;
  select contact_id into una from public.person_links where source = 'property_people' and source_id = pp4;
  update public.person_links set doubt = 'Rbtest doubt' where source = 'property_people' and source_id = pp4;
  j := public.agent_contact_save(una, '{"names":{"first":"Una","last":"Rbfour","legal":"Una May Rbfour"}}');
  out := out || 'a doubted link: no copy, not in on_files: ' || ((select legal_name = 'Una Rbfour' from public.property_people where id = pp4) and j->'copied_to' = '[]'::jsonb
    and public.lead_person_json(una)->'on_files' = '[]'::jsonb and (select legal_name = 'Una May Rbfour' from public.crm_contacts where id = una)) || '; ';
  update public.person_links set resolved_at = now(), resolved_by = 'rbtest' where source = 'property_people' and source_id = pp4;
  j := public.agent_contact_save(una, '{"names":{"first":"Una","last":"Rbfour","legal":"Una Maree Rbfour"}}');
  out := out || 'once answered, the copy goes: ' || ((select legal_name = 'Una Maree Rbfour' from public.property_people where id = pp4) and j->'copied_to' = '["RB 5 Rbtest Street, Rbvale"]'::jsonb
    and (select matched_by <> 'tim' and resolved_by = 'rbtest' and doubt = 'Rbtest doubt' from public.person_links where source = 'property_people' and source_id = pp4)) || '; ';
  -- 2. Undo of an email change that the file has since taken up (no copy recorded) is refused
  j := public.agent_contact_method(una, '{"kind":"email","value":"rb-cp-una.old@example.com","got":"given"}');
  e1 := (j->>'id')::uuid;
  j := public.agent_contact_method(una, jsonb_build_object('edit', jsonb_build_object('id', e1, 'value', 'rb-cp-una.new@example.com')));
  select id into ch from public.crm_contact_changes where contact_id = una and what = 'method_edit' and target = e1;
  out := out || 'an email no file uses changes without asking, no copies: ' || ((j->>'value' = 'rb-cp-una.new@example.com') and (select copies = '[]'::jsonb from public.crm_contact_changes where id = ch)) || '; ';
  update public.property_people set email = 'rb-cp-una.new@example.com' where id = pp4;   -- the property file page takes the new email up
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_person_change_undo(ch, true); ok := false; exception when others then ok := sqlerrm = 'This email is now used for their property pages. Change it there, or edit it here instead of undoing.'; end;
  out := out || 'its Undo refused, even confirmed, nothing changed: ' || (ok and (select value = 'rb-cp-una.new@example.com' from public.crm_contact_methods where id = e1)
    and (select email = 'rb-cp-una.new@example.com' and contact_id = una from public.property_people where id = pp4) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- 4. answers to Tim's questions: any email of theirs not marked found reads them, so changing one asks first
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee@example.com","got":"given"}');
  e2 := (j->>'id')::uuid;
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) values ((select key from public.qa_questions order by key limit 1), lee, '"Rbtest answer"', 'tim', false);
  out := out || 'an email reading their answers is marked: ' || ((select (m->>'signin')::boolean and (m->>'answers')::boolean and m->'places' = '[]'::jsonb from jsonb_array_elements(public.lead_person_json(lee)->'methods') m where m->>'id' = e2::text)) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.new@example.com')));
  out := out || 'changing it asks first (answers, no places), nothing changed: ' || (j->>'needs_confirm' = 'signin' and (j->>'answers')::boolean and j->'places' = '[]'::jsonb
    and (select value = 'rb-cp-lee@example.com' from public.crm_contact_methods where id = e2) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.new@example.com', 'confirm', true)));
  out := out || 'confirmed: changed: ' || ((select value = 'rb-cp-lee.new@example.com' from public.crm_contact_methods where id = e2)) || '; ';
  -- one Save, one call: the value, main and opted out together, one change row each; with a question pending nothing changes
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee.two@example.com","got":"given"}');
  e3 := (j->>'id')::uuid;
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true)));
  out := out || 'one call: the question first (their answers), nothing changed: ' || (j->>'needs_confirm' = 'signin' and (select count(*) from public.crm_contact_changes) = c_n
    and (select not is_primary and opted_out_at is null and value = 'rb-cp-lee.two@example.com' from public.crm_contact_methods where id = e3)) || '; ';
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true, 'confirm', true)));
  out := out || 'confirmed: value, main and opted out in one call, three change rows, the answer the row as it is now: ' || ((select count(*) from public.crm_contact_changes) = c_n + 3
    and (select is_primary and opted_out_at is not null and value = 'rb-cp-lee.three@example.com' from public.crm_contact_methods where id = e3)
    and not (select is_primary from public.crm_contact_methods where id = e2) and (j->>'is_primary')::boolean and j->>'opted_out_at' is not null
    and (select array_agg(what order by at) from public.crm_contact_changes where contact_id = lee and target = e3 and what <> 'method_add') = array['method_edit', 'method_main', 'method_opt_out']) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true)));
  out := out || 'the same again: no change rows: ' || ((select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- control characters in an edited value and platform become spaces
  j := public.agent_contact_method(lee, '{"kind":"social","label":"Rbgram","value":"rb.lee","got":"given"}');
  soc := (j->>'id')::uuid;
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', soc, 'value', E'rb.lee\u0007two', 'label', E'Rb\tgram')));
  out := out || 'control characters stripped from the value and platform: ' || ((select value = 'rb.lee two' and label = 'Rb gram' from public.crm_contact_methods where id = soc)) || '; ';
  -- Main: removing the main one makes the oldest left the main one; its Undo gives main back without a second main
  update public.crm_contact_methods set opted_out_at = null where id = e3;
  perform public.agent_contact_method(lee, jsonb_build_object('main', jsonb_build_object('id', e2)));
  perform public.agent_contact_method(lee, jsonb_build_object('remove', true, 'id', e2));
  out := out || 'the main one removed: the oldest left is the main one: ' || ((select count(*) = 1 and bool_and(id = e3) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_remove' and target = e2;
  perform public.agent_person_change_undo(ch);
  out := out || 'its Undo: main back on it, one main only: ' || ((select count(*) = 1 and bool_and(id = e2) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)) || '; ';
  perform public.agent_contact_method(lee, jsonb_build_object('remove', true, 'id', e2));
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee.four@example.com","got":"given"}');
  perform public.agent_contact_method(lee, jsonb_build_object('main', jsonb_build_object('id', (j->>'id')::uuid)));
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_remove' and target = e2 and undo_of is null order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'another made main since: the Undo brings it back not main, one main only: ' || ((select count(*) = 1 and bool_and(id = (j->>'id')::uuid) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)
    and exists (select 1 from public.crm_contact_methods where id = e2 and not is_primary)) || '; ';
  -- an undo can't be undone
  select id into ch from public.crm_contact_changes where contact_id = lee and undo_of is not null order by at desc limit 1;
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'An undo can''t be undone. Change it again instead.'; end;
  out := out || 'undoing an undo: plain words: ' || (ok) || '; ';
  -- a yes or no that isn't one: plain words
  ok := true;
  begin perform public.agent_contact_method(lee, jsonb_build_object('remove', 'maybe', 'id', e2)); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.x@example.com', 'confirm', 'perhaps'))); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_method(lee, jsonb_build_object('opt_out', jsonb_build_object('id', e2, 'on', 'sometimes'))); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_owns(lee, '{"address":"RB 6 Rbtest Street, Rbvale","current":"zz"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_person_around(lee, '{"remove":[1],"id":"x"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  out := out || 'a yes or no that isn''t one, in each function: plain words: ' || (ok) || '; ';
  -- 6. "Someone in People": every kind, by any of their names; someone new by the very name of someone there is asked about
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, archived_at) values ('person', 'Rbarchived Person', 'lead', 'unknown', now());
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) select 'person', 'Rbmany ' || g, 'lawyer_link', 'unknown' from generate_series(1, 25) g;
  j := public.agent_person_pick('RBRITCHIE');
  out := out || 'pick: by part of a name, any case, a vendor and a lead alike: ' || (exists (select 1 from jsonb_array_elements(j) q where q->>'id' = s_::text)
    and exists (select 1 from jsonb_array_elements(j) q where q->>'name' = 'Rita Rbritchie')) || '; ';
  out := out || 'pick: by the legal name and the name they like to be called too: ' || (exists (select 1 from jsonb_array_elements(public.agent_person_pick('thomas rbtwo')) q where q->>'id' = tom::text)
    and exists (select 1 from jsonb_array_elements(public.agent_person_pick('tommy')) q where q->>'id' = tom::text)) || '; ';
  out := out || 'pick: an archived person left out, nothing for nothing typed, 20 at most, names starting with it first: ' || (public.agent_person_pick('rbarch') = '[]'::jsonb and public.agent_person_pick('  ') = '[]'::jsonb
    and jsonb_array_length(public.agent_person_pick('rbmany')) = 20 and public.agent_person_pick('rbmany')->0->>'name' = 'Rbmany 1'
    and public.agent_person_pick('Olive')->0->>'id' = olive::text) || '; ';
  n := (select count(*) from public.crm_contacts);
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"olive  rbother"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'There''s already someone called Olive Rbother. Choose them, or add a new person anyway.' and d = 'people:' || olive::text; end;
  out := out || 'someone new by the very name of someone in People: asked, with their id, nobody made: ' || (ok and (select count(*) from public.crm_contacts) = n) || '; ';
  j := public.agent_person_around(lee, '{"as":"friend","name":"Olive Rbother","new_anyway":true}');
  out := out || 'a new person anyway: ' || (j->>'matched_by' = 'new' and (j->>'contact_id')::uuid <> olive and (select count(*) from public.crm_contacts) = n + 1) || '; ';
  perform set_config('request.jwt.claims', stranger, true);
  ok := true; begin perform public.agent_person_pick('rb'); ok := false; exception when others then ok := sqlerrm = 'Agent only'; end;
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'pick is Tim''s only: ' || (ok) || '; ';

  -- ── review round 2 (21 December 2026) ──
  -- 1. an email on someone else's record: the add refused as the edit is; the Undo of a removal refused the same way, with their id
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Tia Rbtwelve', 'lead', 'unknown', 'lead') returning id into tia;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Jay Rbthirteen', 'lead', 'unknown', 'lead') returning id into jay;
  j := public.agent_contact_method(tia, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}');
  em_t := (j->>'id')::uuid;
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) values ((select key from public.qa_questions order by key limit 1), tia, '"Rbtest answer two"', 'tim', false);
  perform public.agent_contact_method(tia, jsonb_build_object('remove', true, 'id', em_t));
  select id into ch from public.crm_contact_changes where contact_id = tia and what = 'method_remove' and target = em_t;
  -- (the add while Tia holds it is checked below, once the Undo has put it back)
  ok := true; begin perform public.agent_contact_method(jay, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}'); ok := true; exception when others then ok := false; end;
  out := out || 'review 2: once nobody has it, Jay may be given it: ' || (ok and exists (select 1 from public.crm_contact_methods where contact_id = jay and value_norm = 'rb-cp-tia@example.com')) || '; ';
  c_n := (select count(*) from public.crm_contact_changes); n := (select count(*) from public.crm_contact_methods);
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Jay Rbthirteen''s record' and d = 'person:' || jay::text; end;
  perform set_config('request.jwt.claims', '{"email":"rb-cp-tia@example.com","sub":"66666666-6666-6666-6666-666666666666","role":"authenticated"}', true);
  ok := ok and not public.qa_mine('first_visit', null, tia);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'review 3: so its Undo is not offered: ' || (not public.contact_change_can_undo(ch) and public.contact_change_open(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(tia)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  out := out || 'review 2: the Undo of Tia''s removal is refused with Jay''s id, nothing changed, and Jay reads none of Tia''s answers: ' || (ok and (select count(*) from public.crm_contact_methods) = n
    and (select count(*) from public.crm_contact_changes) = c_n and not exists (select 1 from public.crm_contact_methods where contact_id = tia and kind = 'email')) || '; ';
  -- Jay archived: his record no longer counts, so the Undo goes through; then the add to someone else is refused while Tia has it
  update public.crm_contacts set archived_at = now() where id = jay;
  out := out || 'review 3: with Jay archived the Undo is offered again: ' || (public.contact_change_can_undo(ch)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); exception when others then ok := false; end;
  out := out || 'review 2: with Jay archived, the Undo puts Tia''s email back: ' || (ok and exists (select 1 from public.crm_contact_methods where id = em_t and contact_id = tia)) || '; ';
  update public.crm_contacts set archived_at = null where id = jay;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Wes Rbfourteen', 'lead', 'unknown', 'lead') returning id into wes;
  n := (select count(*) from public.crm_contact_methods); c_n := (select count(*) from public.crm_contact_changes);
  -- (Tia and Jay both hold it now, made in the same moment here: the refusal names the first of them, either way with that one's id)
  ok := true; begin perform public.agent_contact_method(wes, '{"kind":"email","value":" RB-CP-Tia@Example.com ","got":"given"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := (sqlerrm = 'That email is on Tia Rbtwelve''s record' and d = 'person:' || tia::text)
      or (sqlerrm = 'That email is on Jay Rbthirteen''s record' and d = 'person:' || jay::text); end;
  out := out || 'review 2: adding an email someone else has (any case, spaces) is refused with their id, nothing kept: ' || (ok and (select count(*) from public.crm_contact_methods) = n
    and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  out := out || 'review 2: an email they already have, sent again, is not refused (Jay and Tia both hold it from before): ' || ((public.agent_contact_method(jay, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}')->>'contact_id')::uuid = jay) || '; ';
  out := out || 'review 2: a mobile is not checked this way: ' || ((public.agent_contact_method(wes, '{"kind":"mobile","value":"021 000 0041","got":"given"}')->>'kind') = 'mobile') || '; ';
  -- 2. an email copy leaves a row whose link waits on "The same email belongs to more than one person"; other doubts copy as before
  insert into public.properties (address) values (addr6) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp6;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values (addr6, 'Vic Rbsix', 'rb-cp-vic@example.com', x::uuid) returning id into pl6;
  insert into public.properties (address) values (addr7) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp7;
  insert into public.properties (address) values (addr8) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp8;
  select contact_id into vic from public.person_links where source = 'property_people' and source_id = pp6;
  update public.person_links set doubt = 'The same email belongs to more than one person. Check this is the right one.', resolved_at = null where (source = 'property_people' and source_id = pp6) or (source = 'prelisting' and source_id = pl6);
  update public.person_links set doubt = 'Same email as another person with a different name, so kept as a separate person. Check whether they are the same.', resolved_at = null where source = 'property_people' and source_id = pp8;
  select string_agg(coalesce(doubt, '') || '|' || matched_by, ',' order by source, source_id) into k0 from public.person_links where source_id in (pp6, pl6, pp8);
  out := out || 'review 2 set-up: one person on the three rows and the prelisting: ' || ((select count(distinct contact_id) = 1 and bool_and(contact_id = vic) from public.person_links where source_id in (pp6, pp7, pp8, pl6))) || '; ';
  select id into mid from public.crm_contact_methods where contact_id = vic and kind = 'email';
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.new@example.com')));
  out := out || 'review 2: the question lists the place a copy leaves as it is (only the same-email doubt): ' || coalesce(j->>'needs_confirm' = 'signin' and j->'skipped' = jsonb_build_array(addr6)
    and j->'places' = jsonb_build_array(addr6, addr7, addr8), false) || '; ';
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.new@example.com', 'confirm', true)));
  out := out || 'review 2: confirmed: the doubted row and prelisting keep the old email, the others take the new (another doubt kind as before): ' || ((select email = 'rb-cp-vic@example.com' from public.property_people where id = pp6)
    and (select contact_email = 'rb-cp-vic@example.com' from public.prelistings where id = pl6) and (select email = 'rb-cp-vic.new@example.com' from public.property_people where id = pp7)
    and (select email = 'rb-cp-vic.new@example.com' from public.property_people where id = pp8) and j->'copied_to' = jsonb_build_array(addr7, addr8)
    and (select jsonb_array_length(copies) = 2 from public.crm_contact_changes where contact_id = vic and what = 'method_edit' and target = mid)) || '; ';
  out := out || 'review 2: the doubts wait as they were, on Vic: ' || ((select string_agg(coalesce(doubt, '') || '|' || matched_by, ',' order by source, source_id) from public.person_links where source_id in (pp6, pl6, pp8)) = k0
    and (select bool_and(contact_id = vic) from public.person_links where source_id in (pp6, pp7, pp8, pl6))) || '; ';
  update public.person_links set doubt = 'The same email belongs to more than one person. Check this is the right one.', resolved_at = now(), resolved_by = 'rbtest' where source = 'property_people' and source_id = pp7;
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.third@example.com', 'confirm', true)));
  out := out || 'review 2: a same-email doubt already answered is no longer skipped: ' || (j->'copied_to' = jsonb_build_array(addr7, addr8) and (select email = 'rb-cp-vic.third@example.com' from public.property_people where id = pp7)) || '; ';
  -- 4. the Undo of "taken off people around them" when the other person is archived now
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Xan Rbfifteen', 'lead', 'unknown', 'lead') returning id into xan;
  j := public.agent_person_around(wes, jsonb_build_object('as', 'friend', 'contact_id', xan));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(wes, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = wes and what = 'around_remove' and target = rid;
  update public.crm_contacts set archived_at = now() where id = xan;
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'They''re archived now. Bring them back from People''s Archived fold first.'; end;
  out := out || 'review 2: the Undo of taking off someone archived since is refused, nothing changed: ' || (ok and not exists (select 1 from public.crm_relationships where id = rid) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  update public.crm_contacts set archived_at = null where id = xan;
  ok := true; begin perform public.agent_person_change_undo(ch); exception when others then ok := false; end;
  out := out || 'review 2: brought back, the Undo puts them back around them: ' || (ok and exists (select 1 from public.crm_relationships where id = rid)) || '; ';

  -- ── review round 3 (21 December 2026) ──
  -- 1. an emptied legal name: refused on a doubted file row too; allowed with no file; a changed one stays through the file's next save
  insert into public.properties (address) values ('RB 9 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Yan Rbnine', 'rb-cp-yan@example.com', '021 000 0051', 'owner') returning id into pp9;
  select contact_id into yan from public.person_links where source = 'property_people' and source_id = pp9;
  update public.person_links set doubt = 'Rbtest doubt', resolved_at = null where source = 'property_people' and source_id = pp9;
  ok := true; begin perform public.agent_contact_save(yan, '{"names":{"first":"Yan","last":"Rbnine","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 9 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: refused on a row waiting on a doubt too (the file''s trigger fills from it all the same): ' || (ok and (select legal_name = 'Yan Rbnine' from public.crm_contacts where id = yan)) || '; ';
  perform public.agent_contact_save(lee, '{"names":{"first":"Lee","last":"Rblead-Smith","legal":"Lee Rblead-Smith"}}');
  perform public.agent_contact_save(lee, '{"names":{"first":"Lee","last":"Rblead-Smith","legal":""}}');
  out := out || 'review 3: with no property file it can be emptied: ' || ((select legal_name is null from public.crm_contacts where id = lee)) || '; ';
  insert into public.properties (address) values ('RB 10 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Bea Rbten', '', 'rb-cp-bea@example.com', '021 000 0061', 'owner') returning id into pp10;
  select contact_id into bea from public.person_links where source = 'property_people' and source_id = pp10;
  insert into public.properties (address) values ('RB 11 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Bea Rbten', '', 'rb-cp-bea@example.com', '021 000 0061', 'owner') returning id into pp11;
  update public.person_links set doubt = 'Rbtest doubt', resolved_at = null where source = 'property_people' and source_id = pp11;
  select matched_by || '|' || coalesce(doubt, '') into mb10 from public.person_links where source = 'property_people' and source_id = pp10;
  out := out || 'review 3 set-up: Bea on two files, the second waiting on a doubt: ' || ((select count(*) = 2 and bool_and(contact_id = bea) from public.person_links where source_id in (pp10, pp11))) || '; ';
  j := public.agent_contact_save(bea, '{"names":{"first":"Beatrice","last":"Rbtenley","legal":"Beatrice Rbtenley"}}');
  n := (select count(*) from public.crm_contacts);
  update public.property_people set phone = '021 000 0062' where id = pp10;   -- the property file page saves the row's phone
  out := out || 'review 3: a new first, last and legal name, then the file row''s phone saved: she keeps Tim''s legal name and the row is still hers: ' || ((select legal_name = 'Beatrice Rbtenley' and display_name = 'Beatrice Rbtenley' from public.crm_contacts where id = bea)
    and (select legal_name = 'Beatrice Rbtenley' from public.property_people where id = pp10) and (select contact_id = bea and matched_by || '|' || coalesce(doubt, '') = mb10 from public.person_links where source = 'property_people' and source_id = pp10)
    and (select count(*) from public.crm_contacts) = n and j->'copied_to' = '["RB 10 Rbtest Street, Rbvale"]'::jsonb) || '; ';
  update public.property_people set phone = '021 000 0063' where id = pp11;   -- the doubted row the copy skipped, saved with its own (old) name
  out := out || 'review 3, a known edge (reported): the doubted row the copy skipped, saved again with the old name, moves to a new person with a doubt for Tim (her names stay): '
    || ((select contact_id <> bea and doubt is not null from public.person_links where source = 'property_people' and source_id = pp11) and (select count(*) from public.crm_contacts) = n + 1
    and (select legal_name = 'Beatrice Rbtenley' from public.crm_contacts where id = bea)) || '; ';
  -- 2. the reviewer's case: another person shares the old email; Tim changes it (confirmed): no Undo offered, and the Undo itself says why
  insert into public.properties (address) values ('RB 12 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Dee Rbtwelve', 'rb-cp-dee@example.com', '', 'owner') returning id into pp12;
  select contact_id into dee from public.person_links where source = 'property_people' and source_id = pp12;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Eli Rbthirteen', 'lead', 'unknown', 'lead') returning id into eli;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (eli, 'email', 'rb-cp-dee@example.com', true, 'lead', 'given');   -- as the lead screens can
  select id into mid from public.crm_contact_methods where contact_id = dee and kind = 'email';
  j := public.agent_contact_method(dee, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-dee.new@example.com', 'confirm', true)));
  select id into ch from public.crm_contact_changes where contact_id = dee and what = 'method_edit' and target = mid;
  out := out || 'review 3: the email changed (confirmed, with its copy), its Undo not offered (Eli has the old email): ' || ((select value = 'rb-cp-dee.new@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-dee.new@example.com' from public.property_people where id = pp12) and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(dee)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch, true); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Eli Rbthirteen''s record' and d = 'person:' || eli::text; end;
  out := out || 'review 3: an Undo sent anyway says why (not "changed again since"), nothing changed: ' || (ok and (select value = 'rb-cp-dee.new@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-dee.new@example.com' from public.property_people where id = pp12)) || '; ';
  update public.crm_contacts set archived_at = now() where id = eli;
  out := out || 'review 3: Eli archived: offered: ' || (public.contact_change_can_undo(ch)) || '; ';
  update public.crm_contacts set archived_at = null where id = eli;
  -- a legal name added to someone known only from an appraisal: its Undo is offered and lands (the file's own name back, from the
  -- appraisal, which never fills a legal name); once the file row is Tim's own, the Undo would leave it to fill the name again: not offered
  insert into public.properties (address) values ('RB 13 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role, name_from) values (x::uuid, 1, 'Fay Rbeleven', 'rb-cp-fay@example.com', '', 'owner', 'appraisal') returning id into pp13;
  select contact_id into fay from public.person_links where source = 'property_people' and source_id = pp13;
  out := out || 'review 3 set-up: Fay from an appraisal, no legal name: ' || ((select legal_name is null from public.crm_contacts where id = fay)) || '; ';
  perform public.agent_contact_save(fay, '{"names":{"first":"Fay","last":"Rbeleven","legal":"Fay Mary Rbeleven"}}');
  select id into ch from public.crm_contact_changes where contact_id = fay and what = 'names' order by at desc limit 1;
  ok := public.contact_change_can_undo(ch);
  j := public.agent_person_change_undo(ch);
  out := out || 'review 3: offered, and the Undo lands: no legal name, the file''s name and its appraisal mark back: ' || (ok and (select legal_name is null from public.crm_contacts where id = fay)
    and (select legal_name = 'Fay Rbeleven' and name_from = 'appraisal' from public.property_people where id = pp13)) || '; ';
  perform public.agent_contact_save(fay, '{"names":{"first":"Fay","last":"Rbeleven","legal":"Fay Mary Rbeleven"}}');
  select id into ch from public.crm_contact_changes where contact_id = fay and what = 'names' order by at desc limit 1;
  update public.property_people set name_from = 'agent' where id = pp13;   -- the property file page saves the row as Tim's own
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 13 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: then not offered, an Undo sent anyway refused in those words, nothing changed: ' || (ok and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and (select legal_name = 'Fay Mary Rbeleven' from public.crm_contacts where id = fay) and (select legal_name = 'Fay Mary Rbeleven' and name_from = 'agent' from public.property_people where id = pp13)) || '; ';
  -- 3. an email given to someone holds person_find's own lock for it (two sessions: tests/contact-profiles-race.js)
  out := out || 'review 3: the add, the edit and the Undo of an email hold its lock: ' || ((select prosrc ~ '''lw0-person:'' \|\| ky' from pg_proc where proname = 'agent_contact_method')
    and (select prosrc ~ 'ky := ''lw0-person:''' from pg_proc where proname = 'agent_person_change_undo')) || '; ';

  -- ── review round 4 (21 December 2026) ──
  d := null;
  -- 1. the reviewer's case: someone known from a lawyer link (its trigger, never informal, filled their legal name). Emptying it is
  -- refused, as the link's next save (the lawyer's name, email, firm or phone) would fill it again. Shown first in a block undone at once.
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email, phone) values (a1, 'Lana Rblawyer', 'Rbfirm Law', 'rb-cp-lana@example.com', '021 000 0071') returning id into ll1;
  select contact_id into lana from public.person_links where source = 'lawyer_link' and source_id = ll1;
  out := out || 'review 4 set-up: Lana from a lawyer link, her legal name from it, on no property file: ' || coalesce((select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana)
    and not exists (select 1 from public.person_links where contact_id = lana and source = 'property_people'), false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = lana;
    update public.lawyer_links set phone = '021 000 0072' where id = ll1;   -- the lawyer's phone saved
    ok := (select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 4: (the danger, undone at once) emptied, the lawyer link''s next save fills it again: ' || (ok) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_contact_save(lana, '{"names":{"first":"Lana","last":"Rblawyer","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the lawyer details on the agreement for ' || addr1 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: so emptying it is refused, naming their lawyer details, nothing changed: ' || (ok and (select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana)
    and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- an agreement in progress: Ann, unsigned on a sent agreement (its trigger filled her legal name)
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = ann;
    update public.agreement_people set phone = '021 000 0008' where id = ap2;   -- the agreement's phone saved
    ok := (select legal_name = 'Ann Rbagree' from public.crm_contacts where id = ann);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 4: (the danger, undone at once) an agreement in progress fills an emptied legal name again: ' || (ok) || '; ';
  -- (the agreement also put her on the property file, which would be named first: that row taken off the file, role former, so only the
  -- agreement is left)
  update public.property_people set role = 'former' where id in (select source_id from public.person_links where source = 'property_people' and contact_id = ann);
  out := out || 'review 4 set-up: Ann on no current property file row: ' || (not exists (select 1 from public.person_links x join public.property_people r on r.id = x.source_id
    where x.source = 'property_people' and x.contact_id = ann and r.role <> 'former')) || '; ';
  ok := true; begin perform public.agent_contact_save(ann, '{"names":{"first":"Ann","last":"Rbagree","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for ' || addr2 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: so emptying it is refused, naming the agreement: ' || (ok and (select legal_name = 'Ann Rbagree' from public.crm_contacts where id = ann)) || '; ';
  -- (review 5) an agreement that has ended still fills it: "Save adjustments" writes the name to call them and phone on every row of an
  -- agreement, and person_link_ap runs on that whatever the agreement's status (and whether signed or not)
  insert into public.properties (address) values ('RB 15 Rbtest Street, Rbvale') returning id into x;
  insert into public.agreements (property_id, address, status) values (x::uuid, 'RB 15 Rbtest Street, Rbvale', 'ended') returning id into a3;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone) values (a3, 1, 'Hal Rbended', 'rb-cp-hal@example.com', '') returning id into ap3;
  select contact_id into hal from public.person_links where source = 'agreement_people' and source_id = ap3;
  out := out || 'review 4 set-up: Hal unsigned on an ended agreement, his legal name from it, on no property file: ' || coalesce((select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal)
    and not exists (select 1 from public.person_links where contact_id = hal and source = 'property_people'), false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = hal;
    update public.agreement_people set pref_name = 'Hal', phone = '021 000 0015' where agreement_id = a3;   -- as "Save adjustments" writes it
    ok := (select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 5: (the danger, undone at once) emptied, a Save adjustments on the ended agreement fills it again: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(hal, '{"names":{"first":"Hal","last":"Rbended","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for RB 15 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 5: so emptying Hal''s is refused, naming the ended agreement, nothing changed: ' || (ok and (select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal)) || '; ';
  -- (review 5) a SIGNED row on a countersigned agreement, their property file row former: setting id_verified_at (aml_on_lock) runs
  -- agreement_person_after, whose merge_property_person makes a new property file row, and that row's trigger fills it
  insert into public.properties (address) values ('RB 17 Rbtest Street, Rbvale') returning id into p4;
  insert into public.agreements (property_id, address, status) values (p4, 'RB 17 Rbtest Street, Rbvale', 'countersigned') returning id into a4;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone, signed_at) values (a4, 1, 'Ike Rbsigned', 'rb-cp-ike@example.com', '', now()) returning id into ap4;
  select contact_id into ike from public.person_links where source = 'agreement_people' and source_id = ap4;
  update public.property_people set role = 'former' where property_id = p4;
  out := out || 'review 5 set-up: Ike signed on a countersigned agreement, his legal name from it, his property file row former: ' || coalesce((select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike)
    and exists (select 1 from public.property_people where property_id = p4) and not exists (select 1 from public.property_people where property_id = p4 and role <> 'former')
    and public.contact_legal_on_file(ike) = 'the agreement for RB 17 Rbtest Street, Rbvale', false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = ike;
    update public.agreement_people set id_verified_at = now() where id = ap4;   -- as aml_on_lock writes it
    ok := (select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 5: (the danger, undone at once) emptied, id_verified_at set on the signed row fills it again: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(ike, '{"names":{"first":"Ike","last":"Rbsigned","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for RB 17 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 5: so emptying Ike''s is refused, naming the countersigned agreement, nothing changed: ' || (ok and (select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike)
    and (select signed_at is not null and id_verified_at is null from public.agreement_people where id = ap4)) || '; ';
  -- (review 5) the count follows person_links only: the row moved to someone else (its contact_id left as it was) no longer counts for Ike
  -- (Ann's unsigned row on the sent agreement: its contact_id is Ann's; its link moved to Ike for the check, then back)
  update public.person_links set contact_id = ike where source = 'agreement_people' and source_id = ap2;
  out := out || 'review 5: a row whose link is on someone else doesn''t count, though its contact_id is theirs: ' || ((select contact_id = ann from public.agreement_people where id = ap2)
    and public.contact_legal_on_file(ann) is null) || '; ';
  update public.person_links set contact_id = ann where source = 'agreement_people' and source_id = ap2;
  out := out || 'review 5: moved back, it counts again: ' || (public.contact_legal_on_file(ann) = 'the agreement for ' || addr2) || '; ';
  d := null;
  -- 2. a current file row with an EMPTY legal name (from an appraisal) doesn't count: Tim can clear a legal name he typed
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Gus Rbfourteen', 'lead', 'unknown', 'lead') returning id into gus;
  perform public.agent_contact_method(gus, '{"kind":"email","value":"rb-cp-gus@example.com","got":"given"}');
  perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":"Augustus Rbfourteen"}}');
  insert into public.properties (address) values ('RB 14 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role, name_from, source) values (x::uuid, 1, '', 'Gus', 'rb-cp-gus@example.com', '', 'owner', 'appraisal', 'appraisal') returning id into pp14;
  out := out || 'review 4 set-up: Gus on a file row from an appraisal with no legal name: ' || coalesce((select contact_id = gus from public.person_links where source = 'property_people' and source_id = pp14)
    and (select legal_name = '' from public.property_people where id = pp14), false) || '; ';
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: the legal name Tim typed can be cleared: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set phone = '021 000 0081' where id = pp14;   -- the file row saved again
  out := out || 'review 4: and stays clear through the file row''s next save: ' || ((select legal_name is null from public.crm_contacts where id = gus)
    and (select contact_id = gus from public.person_links where source = 'property_people' and source_id = pp14)) || '; ';
  -- the same with spaces only, and a name of two people: neither would fill it (person_link trims spaces, and never stores two people)
  -- (the row held on Gus while it is set up, as a name of two people would otherwise be matched afresh; his legal name set directly, so no copy)
  update public.person_links set matched_by = 'tim' where source = 'property_people' and source_id = pp14;
  update public.property_people set legal_name = '   ', name_from = 'agent' where id = pp14;
  update public.crm_contacts set legal_name = 'Augustus Rbfourteen' where id = gus;
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: a file row whose legal name is only spaces doesn''t count: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set legal_name = 'Gus and Rbella Rbfourteen' where id = pp14;
  update public.crm_contacts set legal_name = 'Augustus Rbfourteen' where id = gus;
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: nor one naming two people: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set legal_name = 'Augustus Rbfourteen' where id = pp14;   -- a name of one person, not from an appraisal: counts
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":"Augustus Rbfourteen"}}');
    perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 14 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: with a name of one person there, refused again: ' || (ok) || '; ';
  update public.property_people set name_from = '' where id = pp14;   -- source still 'appraisal': coalesce passes over null only, so not informal
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 14 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: name_from empty (not null) with source appraisal still counts, as the file''s trigger takes it: ' || (ok) || '; ';
  -- 3. taking someone off people around them, then they are archived: no Undo offered (its Undo would refuse); brought back, offered
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Zed Rbsixteen', 'lead', 'unknown', 'lead') returning id into zed;
  j := public.agent_person_around(wes, jsonb_build_object('as', 'neighbour', 'contact_id', zed));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(wes, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = wes and what = 'around_remove' and target = rid;
  ok := public.contact_change_can_undo(ch);
  update public.crm_contacts set archived_at = now() where id = zed;
  out := out || 'review 4: taken off people around them, then archived: Undo no longer offered (it was before): ' || (ok and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(wes)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'They''re archived now. Bring them back from People''s Archived fold first.'; end;
  out := out || 'review 4: an Undo sent anyway still says why: ' || (ok and not exists (select 1 from public.crm_relationships where id = rid)) || '; ';
  update public.crm_contacts set archived_at = null where id = zed;
  out := out || 'review 4: brought back, offered again: ' || (public.contact_change_can_undo(ch)) || '; ';

  -- ── the log never changes ──
  ok := true; begin update public.crm_contact_changes set label = 'x' where contact_id = s_; ok := false; exception when others then ok := sqlerrm = 'Records in crm_contact_changes cannot be changed or deleted'; end;
  out := out || 'a change row can''t be changed: ' || (ok) || '; ';
  ok := true; begin delete from public.crm_contact_changes where contact_id = s_; ok := false; exception when others then ok := sqlerrm = 'Records in crm_contact_changes cannot be changed or deleted'; end;
  out := out || 'or deleted: ' || (ok) || '; ';

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  ok := true;
  begin perform public.agent_contact_save(s_, '{"temperature":"warming"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_contact_method(s_, jsonb_build_object('main', jsonb_build_object('id', mid))); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_around(s_, jsonb_build_object('as', 'friend', 'contact_id', lee)); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_get(s_); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || 'nobody else may change or read a person: ' || (ok) || '; ';
  perform set_config('request.jwt.claims', agent, true);

  -- ── signed records ──
  out := out || 'the signed agreement person never written: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row)) || '; ';
  out := out || 'no signature changed: ' || ((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before) || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the signing guard still unchanged: ' || ((md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before)) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
