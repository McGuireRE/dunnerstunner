set local statement_timeout = '20s';
-- Rollback test for migration 099 (Leads and People as picture tiles: sources, signs, tags, interest, a person's picture).
-- Run with onboarding/tests/leads-cards-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept: no column, check, index, function or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 078, and 083 and 097 applied first (099 stops without them). Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the
-- builder) as well as on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented
-- rows of its own inside the block (names Rbsomething, emails at example.com, addresses "900n Rbtile Street, Rbvale", numbers 021 000
-- 00xx), all undone by the final raise. Nothing is emailed or texted. It prints true or false only: never a name, number, address or
-- email from a real row. Applying 099 inside it takes the locks of leads, crm_contacts and crm_property_links (columns and checks), so on
-- live it is run at a quiet time.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; x text; y text; n int; fnn text; b0 text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-lc-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  was jsonb := '{"contact_how_word":"9c57ca1b157e19de94d93156d25e34ac","agent_contact_save":"f53ede07cdf1be3649aadfabf574bc63","agent_lead_create":"c801a33c2398f894aaf899cf268d1eae","agent_lead_save":"e21127acedcc5f5e1b93acfd60c37bdd","agent_lead_person":"5f8e7d706550b3d9b28186c055897be1","agent_leads":"6539dcf97328d2d7981ea055b412f557","agent_lead_get":"4a5577a249e10b888a048b9368b8843c","agent_lead_use_record":"6d5f14841e167080de2ed29b35a55461","agent_person_link_resolve":"501e2fee05ad478c982b1d7bc99fd665","agent_person_archive":"c7cef193fa13420bbb3bdc8367c47fe6","agent_person_get":"41c7ebec3fb6504f598d6644a0163beb","contact_change_group":"8e19d17d90a4370ad06d0fe490dab13c","contact_change_state":"01f60f0e8eff318185c15e8e92f04cd3","contact_change_fits":"0025f2c285a6e5e7bdb1148bebb84c1d","contact_change_can_undo":"84a429e7f505be894678413be94dd137","agent_person_change_undo":"d56a82bd5781ec1a5f284c0ee1b85bd9","agent_person_double_join":"06f44a8468555540368ac159210fdee7","agent_home_double_join":"dc94219d4841d5512f27982ec17e6874","agent_goal_double_join":"7b5664891f554a8f5b9885aadea9adb4"}';
  replaced text[] := array['contact_how_word', 'agent_contact_save', 'agent_lead_create', 'agent_lead_save', 'agent_lead_person', 'agent_leads', 'agent_lead_get', 'agent_lead_use_record', 'agent_person_link_resolve', 'agent_person_archive', 'agent_person_get', 'contact_change_group', 'contact_change_state', 'contact_change_fits', 'contact_change_can_undo', 'agent_person_change_undo', 'agent_person_double_join', 'agent_home_double_join', 'agent_goal_double_join'];
  tims text[] := array['agent_lead_sources', 'agent_tags', 'agent_person_tag', 'agent_person_interest', 'agent_person_card', 'agent_people_cards'];
  lists text[] := array['crm_sources', 'lead_sign_keys', 'lead_signs_ok', 'crm_tag_clean', 'crm_tag_fold'];
  inner_ text[] := array['lead_source_in', 'lead_signs_in', 'lead_source_read', 'person_card_fits', 'person_card_doc', 'person_tags_json', 'person_interests_json', 'person_find_text', 'lead_tile_json', 'person_join_carry', 'person_join_take'];
  acl_before jsonb := '{}'; dbl_before text; fns_before text; trg_before text; pol_before text; leads_before text; people_before text; links_before text; sig_before text; guard_before text; props_n int;
  l1 uuid; l2 uuid; l3 uuid; l4 uuid; l5 uuid; l6 uuid; l7 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; c6 uuid; c7 uuid; pf uuid; pr1 uuid; pr2 uuid; hs uuid; doc uuid; doc2 uuid; doc3 uuid; doc4 uuid; doc5 uuid; src text; pp uuid; ll uuid; ag uuid; lk uuid; lk2 uuid; ch uuid; tg uuid; pl uuid; old_ uuid;
  today date := (now() at time zone 'Pacific/Auckland')::date; tl_before int;
begin
  perform set_config('lock_timeout', '3s', true);   -- on live it gives way rather than make anyone queue behind it
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.crm_contact_changes') is null or to_regclass('public.for_sale_homes') is null then raise exception 'STOPPED: 067 or 072 is not here, so 099 was not run'; end if;
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is null then raise exception 'STOPPED: 083 ("Same person" never loses a no) is not here. It goes on first, so 099 was not run'; end if;
  if to_regprocedure('public.person_join_rest(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 097 (the check for doubles) is not here. It goes on first, so 099 was not run'; end if;
  if to_regprocedure('public.crm_sources()') is not null then raise exception 'STOPPED: 099 is already applied here'; end if;

  -- ── before 099 ──
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc, coalesce(p.proacl::text, '') into b0, x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    acl_before := acl_before || jsonb_build_object(fnn, x);
    if md5(b0) is distinct from was->>fnn then out := out || upper(fnn) || ' HERE IS NOT THE LIVE BODY 099 WAS WRITTEN FROM; '; end if;
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (replaced);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into people_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into links_before from public.crm_property_links q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));

  -- (whole-line comments left out, as the block that applies 099 leaves them out)
  select string_agg(p.proname || ':' || md5((select string_agg(q.v, E'\n' order by q.i) from regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where q.v !~ '^\s*--')), ',' order by p.proname) into dbl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';

  execute $mig$set local lock_timeout = '5s';
do $guard$ begin
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is null then
    raise exception 'STOPPED: 099 goes on after 083 ("Same person" never loses a no), and 083 is not here. Nothing was changed. Put 083 on first, then 099';
  end if;
  if (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.agent_person_link_resolve(uuid,boolean)')) is distinct from '501e2fee05ad478c982b1d7bc99fd665' then
    raise exception 'STOPPED: agent_person_link_resolve is not the one 083 left, so 099 would undo a change to it. Nothing was changed. Read it again and put 099''s marked lines into it';
  end if;
  if to_regprocedure('public.person_join_rest(uuid,uuid,uuid)') is null then
    raise exception 'STOPPED: 099 goes on after 097 (the check for doubles), and 097 is not here. Nothing was changed. Put 097 on first, then 099';
  end if;
  if exists (select 1 from (values ('agent_person_double_join', '06f44a8468555540368ac159210fdee7'), ('agent_home_double_join', 'dc94219d4841d5512f27982ec17e6874'), ('agent_goal_double_join', '7b5664891f554a8f5b9885aadea9adb4')) v(f, h)
      where v.h is distinct from (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.' || v.f || '(uuid,uuid,text)'))) then
    raise exception 'STOPPED: a join in the check for doubles is not the one 097 left, so 099 would undo a change to it. Nothing was changed. Read it again and put 099''s marked lines into it';
  end if;
end $guard$;

do $$ begin
  if exists (select 1 from public.crm_contacts where how_met = 'letter') then
    raise exception '099: someone already has how_met "letter" (it read "Letter"). Settle those first: it is about to read "Golden Letters"';
  end if;
end $$;
create function public.crm_sources() returns text[] language sql immutable set search_path = public as $$
  select array['spotted', 'letter', 'door_knocking', 'event', 'community_group', 'referral', 'relationship', 'online', 'sales_report', 'phone', 'open_home', 'other']
$$;
comment on function public.crm_sources() is '099: the one source list, for a lead''s source and a person''s "How you met". Words: contact_how_word, and SOURCES in onboarding/src/tiles-core.js.';
alter table public.crm_contacts drop constraint crm_contacts_how_met_check;
alter table public.crm_contacts add constraint crm_contacts_how_met_check check (how_met is null or how_met = any (public.crm_sources()));

create function public.lead_sign_keys() returns text[] language sql immutable set search_path = public as $$
  select array['vacant', 'skip', 'tidy', 'garden', 'building', 'scaffolding', 'painting', 'other']
$$;
create function public.lead_signs_ok(s text[]) returns boolean language sql immutable set search_path = public as $$
  select s is not null and s <@ public.lead_sign_keys() and array_position(s, null) is null and cardinality(s) = (select count(distinct x) from unnest(s) x)
$$;
alter table public.leads add column source text, add column signs text[] not null default '{}';
alter table public.leads add constraint leads_source_check check (source is null or source = any (public.crm_sources()));
alter table public.leads add constraint leads_signs_check check (public.lead_signs_ok(signs));
comment on column public.leads.source is '099: how Tim found it (crm_sources); came_from stays beside it as his own words. Null reads as sales_report when came_from says the Dunedin sales report (lead_source_read).';
comment on column public.leads.signs is '099: what tipped Tim off (lead_sign_keys), in the list''s order.';
create function public.lead_source_in(v text) returns text language plpgsql immutable set search_path = public as $$
begin
  v := nullif(btrim(coalesce(v, '')), '');
  if v is not null and not v = any (public.crm_sources()) then raise exception 'Choose where it came from'; end if;
  return v;
end $$;
create function public.lead_signs_in(j jsonb) returns text[] language plpgsql immutable set search_path = public as $$
begin
  if coalesce(jsonb_typeof(j), 'null') = 'null' then return '{}'; end if;
  if jsonb_typeof(j) <> 'array' or exists (select 1 from jsonb_array_elements(j) e where jsonb_typeof(e) <> 'string' or not (e #>> '{}') = any (public.lead_sign_keys())) then
    raise exception 'Choose what tipped you off from the list';
  end if;
  return array(select k from unnest(public.lead_sign_keys()) with ordinality u(k, i) where exists (select 1 from jsonb_array_elements_text(j) x where x = k) order by i);
end $$;
create function public.lead_source_read(p_source text, p_came_from text) returns text language sql immutable set search_path = public as $$
  select coalesce(p_source, case when p_came_from like 'Dunedin sales report%' then 'sales_report' end)
$$;

create function public.crm_tag_clean(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(translate(normalize(translate(coalesce(t, ''), E'\u00ad\u200b\u200c\u200d\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2060\u2066\u2067\u2068\u2069\ufeff', ''), NFC), E'\t\n\x0b\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000', repeat(' ', 24)), ' +', ' ', 'g'), ' ')
$$;
create function public.crm_tag_fold(t text) returns text language sql immutable set search_path = public as $$
  select lower(public.crm_tag_clean(t))
$$;
create unique index crm_tags_fold on public.crm_tags (public.crm_tag_fold(name));
alter table public.crm_tags add constraint crm_tags_name_length check (length(btrim(name)) between 1 and 40);
comment on index public.crm_tags_fold is '099: "Church", "church" and " Church " are one tag.';

alter table public.crm_property_links drop constraint crm_property_links_role_check;
alter table public.crm_property_links add constraint crm_property_links_role_check check (role in ('owner', 'vendor', 'purchaser', 'prospective_buyer', 'tenant', 'landlord', 'occupier',
  'solicitor', 'broker', 'enquirer', 'open_home_attendee', 'neighbour', 'referrer', 'other', 'trustee', 'executor', 'contact', 'viewing'));

alter table public.crm_contacts add column card_doc_id uuid references public.property_documents(id) on delete set null;
comment on column public.crm_contacts.card_doc_id is '099: the photo Tim picked as their picture (agent_person_card); read only while it is still a picture filed with them (person_card_doc).';
create index crm_contacts_card_doc on public.crm_contacts (card_doc_id) where card_doc_id is not null;
alter table public.crm_contact_changes drop constraint crm_contact_changes_what_check;
alter table public.crm_contact_changes add constraint crm_contact_changes_what_check check (what in ('names', 'temperature', 'how_met', 'consent', 'notes', 'want', 'method_add', 'method_edit',
  'method_remove', 'method_main', 'method_opt_out', 'method_given', 'owns_add', 'owns_remove', 'around_add', 'around_remove', 'tag_add', 'tag_remove', 'interest_add', 'interest_remove', 'picture'));

create function public.person_card_fits(p_contact uuid, p_doc uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.property_documents d where d.id = p_doc and d.contact_id = p_contact and d.archived_at is null and d.thumb_path is not null
    and d.kind in ('Photo', 'Post or listing screenshot'))
$$;
create function public.person_card_doc(p_contact uuid) returns uuid language sql stable set search_path = public as $$
  select c.card_doc_id from public.crm_contacts c where c.id = p_contact and c.card_doc_id is not null and public.person_card_fits(c.id, c.card_doc_id)
$$;
create function public.person_tags_json(p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by lower(t.name), t.id), '[]'::jsonb)
    from public.crm_contact_tags x join public.crm_tags t on t.id = x.tag_id where x.contact_id = p_contact
$$;
create function public.person_interests_json(p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'how', case x.role when 'enquirer' then 'enquired' when 'open_home_attendee' then 'open_home' else 'viewing' end,
      'on', x.started_on, 'property_id', x.property_id, 'address', p.address, 'profile_only', p.profile_only) order by x.started_on desc nulls last, x.created_at desc), '[]'::jsonb)
    from public.crm_property_links x join public.properties p on p.id = x.property_id
   where x.contact_id = p_contact and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing') and not public.property_is_removed(p.id)
$$;
create function public.person_find_text(p_contact uuid) returns text language sql stable set search_path = public as $$
  select lower(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name, c.first_name, c.last_name, c.organisation_name,
    (select string_agg(case when m.kind in ('mobile', 'phone') then concat_ws(' ', n.d, case when n.d like '64%' then '0' || substr(n.d, 3) end) else m.value end, ' ')
       from public.crm_contact_methods m cross join lateral (select regexp_replace(m.value, '[^0-9]', '', 'g') d) n where m.contact_id = c.id)))
  from public.crm_contacts c where c.id = p_contact
$$;
create function public.lead_tile_json(p_lead uuid) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('source', public.lead_source_read(l.source, l.came_from), 'signs', to_jsonb(l.signs),
      'last_touch', (select max(m.occurred_at) from public.crm_communications m where m.channel not in ('note', 'sighting') and m.id in (select x.communication_id from public.crm_communication_links x
          where x.lead_id = l.id or x.contact_id = any (w.ids))),
      'tasks_open', cardinality(k.ids), 'tasks_overdue', cardinality(k.late), 'task_ids', to_jsonb(k.ids), 'task_late_ids', to_jsonb(k.late),
      'tags', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by lower(t.name), t.id), '[]'::jsonb) from public.crm_tags t
          where t.id in (select x.tag_id from public.crm_contact_tags x where x.contact_id = any (w.ids))),
      'interests', (select coalesce(jsonb_agg(i || jsonb_build_object('contact_id', u) order by i->>'on' desc nulls last), '[]'::jsonb) from unnest(w.ids) u cross join lateral jsonb_array_elements(public.person_interests_json(u)) i),
      'person_card_doc_id', public.person_card_doc(l.contact_id),
      'find', lower(concat_ws(' ', l.place, (select p.address from public.properties p where p.id = l.property_id), l.came_from, l.notes, l.said, l.told_by, l.link))
        || coalesce((select ' ' || string_agg(public.person_find_text(u), ' ') from (select unnest(w.ids) u union select l.told_by_contact_id) q where u is not null), ''))
    from public.leads l
    cross join lateral (select array(select lp.contact_id from public.lead_people lp where lp.lead_id = l.id union select l.contact_id where l.contact_id is not null) ids) w
    cross join lateral (select array(select t.id from public.crm_tasks t where t.done_at is null and (t.lead_id = l.id or (t.lead_id is null and t.contact_id = any (w.ids))) order by t.id) ids,
      array(select t.id from public.crm_tasks t where t.done_at is null and (t.lead_id = l.id or (t.lead_id is null and t.contact_id = any (w.ids)))
        and (t.due_at at time zone 'Pacific/Auckland')::date < (now() at time zone 'Pacific/Auckland')::date order by t.id) late) k
   where l.id = p_lead
$$;

CREATE OR REPLACE FUNCTION public.contact_how_word(h text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $$
  select case h when 'spotted' then 'Spotted it' when 'letter' then 'Golden Letters' when 'door_knocking' then 'Door knocking' when 'event' then 'Event'
    when 'community_group' then 'Community group' when 'referral' then 'Referral' when 'relationship' then 'Relationship' when 'online' then 'Online'
    when 'sales_report' then 'Sales report' when 'phone' then 'Phoned in' when 'open_home' then 'Open home' when 'other' then 'Other' else 'Not noted' end
$$;

CREATE OR REPLACE FUNCTION public.agent_contact_save(p_contact uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
    if v is not null and not v = any (public.crm_sources()) then raise exception 'Choose how you met'; end if;   -- 072, 099: the one source list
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
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_create(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare k text := coalesce(p->>'kind', ''); pl text; ad text; pid uuid; lid uuid; matched boolean := false; made boolean := false; person jsonb := null;
  ck text := nullif(btrim(coalesce(p->>'client_key', '')), ''); again jsonb;   -- 060
  cid0 uuid;   -- 061
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if ck is not null and ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That capture key is not right'; end if;   -- 060
  if ck is not null then perform pg_advisory_xact_lock(hashtext('lead-key:' || ck)); select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
  if again is not null then return again; end if;   -- 060
  if nullif(p->>'contact_id', '') is not null then begin cid0 := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end; end if;   -- 061
  if cid0 is not null and not exists (select 1 from public.crm_contacts where id = cid0 and archived_at is null) then raise exception 'Person not found'; end if;   -- 061
  begin   -- 060: everything below is undone if the key turns out to be taken (the unique index is the backstop)
  if k not in ('seller', 'buyer') then raise exception 'Choose seller or buyer'; end if;
  pl := public.lead_text(p, 'place', 300); ad := public.lead_addr(p->>'address');
  if cid0 is null then   -- 061: a goal for a known person needs nothing more (a seller's place may be "Address not known yet")
  if pl = '' and ad = '' and nullif(p->>'property_id', '') is null and public.lead_text(p, 'notes', 20000) = '' and public.lead_text(p, 'said', 4000) = ''
     and public.lead_text(p, 'link', 1000) = '' and coalesce(btrim(p->>'name'), '') = '' and coalesce(btrim(p->>'email'), '') = '' and coalesce(btrim(p->>'phone'), '') = ''
     and coalesce(btrim(p->>'social'), '') = '' then
    raise exception 'Add a place, a name, a link or a line of notes';
  end if;
  end if;   -- 061
  if k = 'seller' then
    if nullif(p->>'property_id', '') is not null then
      begin pid := (p->>'property_id')::uuid; exception when others then raise exception 'Property not found'; end;
      if not exists (select 1 from public.properties where id = pid) then raise exception 'Property not found'; end if;
      if public.property_is_removed(pid) then raise exception 'This property file is in Removed. Bring it back first'; end if;
      matched := true;
    else
      if length(ad) >= 3 and not coalesce((p->>'different')::boolean, false)
         and not exists (select 1 from public.properties o where lower(public.lead_addr(o.address)) = lower(ad)) then
        select o.address into pl from public.properties o where o.address <> '' and public.appraisal_addr_same(o.address, ad) order by o.created_at limit 1;
        if pl is not null then raise exception 'That address looks like one on record as "%". Choose it, or say it is a different property', pl; end if;
        pl := public.lead_text(p, 'place', 300);
      end if;
      select x.property_id, x.made into pid, made from public.lead_property_for(ad) x;
      matched := not made;
    end if;
    if pl = '' then pl := coalesce(nullif((select address from public.properties where id = pid), ''), ad); end if;
  else
    if ad <> '' and pl = '' then pl := left(ad, 300); end if;
  end if;
  insert into public.leads (kind, place, property_id, came_from, link, told_by, said, notes, source, signs)   -- 099
  values (k, left(pl, 300), pid, public.lead_text(p, 'came_from', 200), public.lead_text(p, 'link', 1000), public.lead_text(p, 'told_by', 200),
          public.lead_text(p, 'said', 4000), public.lead_text(p, 'notes', 20000), public.lead_source_in(p->>'source'), public.lead_signs_in(p->'signs'))   -- 099
  returning id into lid;
  if ck is not null then update public.leads set client_key = ck where id = lid; end if;   -- 060
  if pid is not null and not (select profile_only from public.properties where id = pid) then update public.leads set became_file_at = now() where id = lid; end if;
  if cid0 is not null then person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid0)); else   -- 061
  if coalesce(btrim(p->>'name'), '') <> '' or coalesce(btrim(p->>'email'), '') <> '' or coalesce(btrim(p->>'phone'), '') <> '' or coalesce(btrim(p->>'social'), '') <> '' then
    person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'name', p->>'name', 'email', p->>'email', 'email_got', coalesce(p->>'email_got', 'given'),
      'email_where', p->>'email_where', 'phone', p->>'phone', 'phone_got', coalesce(p->>'phone_got', 'given'), 'phone_where', p->>'phone_where',
      'social', p->>'social', 'social_label', p->>'social_label', 'social_got', coalesce(p->>'social_got', p->>'email_got', 'given'), 'social_where', coalesce(p->>'social_where', p->>'email_where')));
  end if;
  end if;   -- 061
  if person is not null and person->>'doubt' is not null then person := person || jsonb_build_object('doubt_contact', (select x.doubt_contact_id from public.person_links x where x.source = 'lead' and x.source_id = lid)); end if;   -- 061
  return jsonb_build_object('id', lid, 'property_id', pid, 'matched', matched, 'made', made, 'person', person,
    'file', pid is not null and not coalesce((select profile_only from public.properties where id = pid), false));
  exception when unique_violation then   -- 060
    if ck is not null then select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
    if again is null then raise; end if;   -- 060
    return again;   -- 060
  end;   -- 060
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_save(p_id uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.leads; pr public.properties; a text; other public.properties; k0 text; k1 text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  update public.leads set
    place = case when p ? 'place' then public.lead_text(p, 'place', 300) else place end,
    came_from = case when p ? 'came_from' then public.lead_text(p, 'came_from', 200) else came_from end,
    link = case when p ? 'link' then public.lead_text(p, 'link', 1000) else link end,
    told_by = case when p ? 'told_by' then public.lead_text(p, 'told_by', 200) else told_by end,
    said = case when p ? 'said' then public.lead_text(p, 'said', 4000) else said end,
    notes = case when p ? 'notes' then public.lead_text(p, 'notes', 20000) else notes end,
    source = case when p ? 'source' then public.lead_source_in(p->>'source') else source end,   -- 099
    signs = case when p ? 'signs' then public.lead_signs_in(p->'signs') else signs end   -- 099
  where id = l.id;
  if p ? 'address' then
    if l.property_id is null then raise exception 'A buyer lead has no property address'; end if;
    select * into pr from public.properties where id = l.property_id for update;
    if not pr.profile_only then raise exception 'This property is a file now. Change its address on the property file'; end if;
    a := public.lead_addr(p->>'address');
    if a <> '' and length(a) < 3 then raise exception 'Add the address'; end if;
    if length(a) > 300 then raise exception 'That address is too long'; end if;
    if a <> '' then
      perform pg_advisory_xact_lock(hashtext('lw1-address:' || lower(a)));
      select * into other from public.properties o where o.id <> pr.id and (lower(public.lead_addr(o.address)) = lower(a) or public.appraisal_addr_same(o.address, a)) order by o.created_at limit 1;
      if other.id is not null and other.profile_only then raise exception 'That address is already on record as "%", a place that is not a property file. Use that record, so the place keeps one record', other.address; end if;   -- 061
      if other.id is not null then raise exception 'That address is already on record as "%". Close this lead and capture it again from that address, so the place keeps one record', other.address; end if;
    end if;
    k0 := public.sales_prop_key(pr.address); k1 := public.sales_prop_key(a);
    update public.properties set address = a where id = pr.id;
    if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
    if (select place from public.leads where id = l.id) = '' then update public.leads set place = left(a, 300) where id = l.id; end if;
  end if;
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_person(p_id uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.leads; a text := coalesce(p->>'as', ''); cid uuid; mb text; dbt text; dc uuid; nm text; em text; ph text; so text; ofc uuid; kf boolean := false; fnd uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if a not in ('main', 'owner', 'told_by', 'partner', 'family', 'referred_by', 'lawyer', 'neighbour', 'friend', 'other') then raise exception 'Say who this person is'; end if;
  if a = 'owner' and l.property_id is null then raise exception 'A buyer lead has no property to own'; end if;
  nm := public.lead_text(p, 'name', 200); em := lower(public.lead_text(p, 'email', 200)); ph := public.lead_text(p, 'phone', 40); so := public.lead_text(p, 'social', 300);
  if nullif(p->>'contact_id', '') is not null then
    begin cid := (p->>'contact_id')::uuid; exception when others then raise exception 'Person not found'; end;
    if not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    mb := 'record';
  else
    if nm = '' and em = '' and ph = '' and so = '' then raise exception 'Add a name, an email, a number or where to message them'; end if;
    if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if;
    if nm = '' and em = '' then
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      mb := 'new';
    else
      select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc
        from public.person_find(nm, null, em, l.property_id, true, 'lead') x;
      if cid is null then raise exception 'Add a name or an email'; end if;
      if mb = 'new' then update public.crm_contacts set relationship = 'lead', display_name = case when nm = '' then '' else display_name end where id = cid; end if;
    end if;
  end if;
  if mb = 'new' and a in ('main', 'owner') and l.source is not null then update public.crm_contacts set how_met = l.source where id = cid and how_met is null; end if;   -- 099
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found');
  if em <> '' then kf := public.lead_method(cid, 'email', em, null, coalesce(p->>'email_got', 'given'), p->>'email_where', null) = any(fnd); end if;
  if ph <> '' then kf := public.lead_method(cid, 'phone', ph, null, coalesce(p->>'phone_got', 'given'), p->>'phone_where', null) = any(fnd) or kf; end if;
  if so <> '' then kf := public.lead_method(cid, 'social', so, p->>'social_label', coalesce(p->>'social_got', 'given'), p->>'social_where', null) = any(fnd) or kf; end if;
  if mb = 'new' and dbt is null and a in ('main', 'owner') then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;   -- 061
  if a = 'main' then
    if l.contact_id is not null and l.contact_id <> cid and l.property_id is not null then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date)
       where contact_id = l.contact_id and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
    if l.contact_id is not null and l.contact_id <> cid then delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id and contact_id = l.contact_id); delete from public.lead_people where lead_id = l.id and contact_id = l.contact_id; end if;   -- 061
    perform public.lead_people_put(l.id, cid, null, true);   -- 061
    update public.leads set contact_id = cid where id = l.id;
    perform public.lead_stamp_connected(l.id);   -- 061 (re-review R2): a person already a contact makes the goal connected at once
    insert into public.person_links as x (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id)
    values (cid, 'lead', l.id, l.property_id, case when l.property_id is not null and coalesce((p->>'owner')::boolean, true) then 'owner' end, mb, dbt, dc)
    on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, role = excluded.role,
      matched_by = excluded.matched_by, doubt = excluded.doubt, doubt_contact_id = excluded.doubt_contact_id, resolved_at = null, resolved_by = null, updated_at = now();
  end if;
  if a = 'owner' then perform public.lead_people_put(l.id, cid, 'co_owner', false); end if;   -- 061: another owner is on the lead too, selling together
  if a = 'owner' and dbt is not null then update public.person_links x set doubt = dbt, doubt_contact_id = dc, matched_by = mb, updated_at = now() from public.lead_people r where x.source = 'lead_person' and x.source_id = r.id and r.lead_id = l.id and r.contact_id = cid; end if;   -- 061
  if (a = 'main' and l.property_id is not null and coalesce((p->>'owner')::boolean, true)) or a = 'owner' then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
    values (cid, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
  end if;
  if a = 'told_by' then update public.leads set told_by_contact_id = cid where id = l.id; end if;
  if a not in ('main', 'owner', 'told_by') then
    ofc := coalesce(nullif(p->>'of_contact', '')::uuid, l.contact_id);
    if ofc is null then raise exception 'Add the person to connect with first'; end if;
    if ofc = cid then raise exception 'That is the same person'; end if;
    insert into public.crm_relationships (from_contact_id, to_contact_id, relationship, notes, started_on)
    values (ofc, cid, a, nullif(public.lead_text(p, 'note', 500), ''), current_date) on conflict (from_contact_id, to_contact_id, relationship) do nothing;
  end if;
  return jsonb_build_object('contact_id', cid, 'matched_by', mb, 'doubt', dbt, 'kept_found', kf);
end $$;

CREATE OR REPLACE FUNCTION public.agent_leads()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'property_id', l.property_id,
      'address', p.address, 'profile_only', p.profile_only, 'contact_id', l.contact_id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'connected_at', l.connected_at,
      'lockedon_added_at', l.lockedon_added_at, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
      'created_at', l.created_at, 'updated_at', l.updated_at,
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null))
      || jsonb_build_object('relationship', c.relationship, 'people', public.lead_people_json(l.id), 'doubts', public.lead_doubts_json(l.id))
      || jsonb_build_object('card_doc_id', public.lead_card_doc(l.id))   -- 063: the picture Tim picked for the card, while it is still one of the goal's pictures
      || jsonb_build_object('came_from', l.came_from)   -- 068: where the lead came from (the sales report's leads say so on the list)
      || public.lead_tile_json(l.id)   -- 099: source, signs, last touch, open tasks, the people's tags and interests, their picked picture and the search text
      order by l.created_at desc), '[]'::jsonb)
    from public.leads l left join public.properties p on p.id = l.property_id left join public.crm_contacts c on c.id = l.contact_id);
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_get(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.leads; out jsonb; k text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
  k := public.sales_prop_key((select address from public.properties where id = l.property_id));
  out := to_jsonb(l) || jsonb_build_object(
    'property', (select jsonb_build_object('id', p.id, 'address', p.address, 'profile_only', p.profile_only, 'stage', p.stage, 'title_ref', p.title_ref, 'found', p.found,
        'description', p.description) from public.properties p where p.id = l.property_id),
    'person', case when l.contact_id is not null then public.lead_person_json(l.contact_id) end,
    'told_by_person', case when l.told_by_contact_id is not null then (select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '')) from public.crm_contacts c where c.id = l.told_by_contact_id) end,
    'owners', (select coalesce(jsonb_agg(public.lead_person_json(x.contact_id) || jsonb_build_object('link_id', x.id) order by x.created_at), '[]'::jsonb)
        from public.crm_property_links x where l.property_id is not null and x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.contact_id is distinct from l.contact_id),
    'around', (select coalesce(jsonb_agg(public.lead_person_json(r.to_contact_id) || jsonb_build_object('relationship_id', r.id, 'as', r.relationship) order by r.created_at), '[]'::jsonb)
        from public.crm_relationships r join public.crm_contacts o on o.id = r.to_contact_id and o.archived_at is null where r.from_contact_id = l.contact_id),
    'touches', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'occurred_at', m.occurred_at, 'summary', m.summary,
        'contact_id', (select x.contact_id from public.crm_communication_links x where x.communication_id = m.id and x.contact_id is not null order by (x.lead_id = l.id) desc nulls last, x.created_at limit 1),
        'lead_id', (select x.lead_id from public.crm_communication_links x where x.communication_id = m.id and x.lead_id is not null order by x.created_at limit 1)) order by m.occurred_at desc), '[]'::jsonb)
        from public.crm_communications m where exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and (x.lead_id = l.id
          or x.contact_id in (select lp.contact_id from public.lead_people lp where lp.lead_id = l.id) or x.contact_id = l.contact_id))),
    'steps', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at, 'done_at', t.done_at) order by t.done_at desc nulls first, t.created_at desc), '[]'::jsonb)
        from public.crm_tasks t where t.lead_id = l.id),
    'place_notes', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
        from public.property_notes n where k is not null and n.prop_key = k and n.removed_at is null),
    'note_key', k,
    'people', (select coalesce(jsonb_agg(public.lead_person_json(lp.contact_id) || jsonb_build_object('part', lp.part, 'connect_first', lp.connect_first, 'row_id', lp.id)
        order by lp.connect_first desc, lp.created_at), '[]'::jsonb) from public.lead_people lp where lp.lead_id = l.id),
    'doubts', public.lead_doubts_json(l.id),
    'want', public.lead_want_json(l.id),
    'source', public.lead_source_read(l.source, l.came_from));   -- 099: a sales report lead reads as one until Tim sets a source
  return out;
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_use_record(p_id uuid, p_property uuid, p_address text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.leads; old public.properties; tg public.properties; a text := public.lead_addr(p_address); k0 text; k1 text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if l.property_id is null then raise exception 'A buyer lead has no property address'; end if;
  select * into old from public.properties where id = l.property_id for update;
  if not old.profile_only then raise exception 'This property is a file now. Change its address on the property file'; end if;
  select * into tg from public.properties where id = p_property for update;
  if tg.id is null or tg.id = old.id then raise exception 'That record is not there now'; end if;
  if not tg.profile_only then raise exception 'That address is a property file. Close this lead and capture it again from that address, so the place keeps one record'; end if;
  if public.property_is_removed(tg.id) then raise exception 'That address is a property file in Removed'; end if;
  if length(a) < 3 or not (lower(public.lead_addr(tg.address)) = lower(a) or public.appraisal_addr_same(tg.address, a)) then raise exception 'That record is for another address'; end if;
  if exists (select 1 from public.property_documents d where d.property_id = old.id) then raise exception 'This lead''s place has its own photos or documents, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.property_fact_values f where f.property_id = old.id) then raise exception 'This lead''s place has its own profile, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.leads o where o.property_id = old.id and o.id <> l.id) then raise exception 'Another lead shares this place, so it keeps its own record'; end if;
  update public.leads set property_id = tg.id, place = case when place = '' or place = old.address then left(tg.address, 300) else place end where id = l.id;
  update public.person_links set property_id = tg.id, updated_at = now() where property_id = old.id and ((source = 'lead' and source_id = l.id) or (source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id)));
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
  select o.contact_id, tg.id, 'owner', true, current_date, 'lead' from public.crm_property_links o
   where o.property_id = old.id and o.role = 'owner' and o.is_current and o.source = 'lead'
  on conflict (contact_id, property_id, role) do update set
    is_current = case when x.source = 'lead' then true else x.is_current end,
    ended_on = case when x.source = 'lead' then null else x.ended_on end;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and source = 'lead';
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, notes, source)   -- 099
  select o.contact_id, tg.id, o.role, true, o.started_on, o.notes, o.source from public.crm_property_links o where o.property_id = old.id and o.is_current and o.role in ('enquirer', 'open_home_attendee', 'viewing')   -- 099
  on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null, started_on = greatest(x.started_on, excluded.started_on);   -- 099
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and is_current and role in ('enquirer', 'open_home_attendee', 'viewing');   -- 099
  update public.crm_tasks set property_id = tg.id where lead_id = l.id and property_id = old.id;
  update public.crm_communication_links set property_id = tg.id where lead_id = l.id and property_id = old.id;
  k0 := public.sales_prop_key(old.address); k1 := public.sales_prop_key(tg.address);
  if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
  if old.address <> '' and not exists (select 1 from public.crm_property_links x where x.property_id = old.id and x.is_current) then update public.properties set address = '' where id = old.id; end if;
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $$;

create function public.person_join_carry(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, notes, source)
  select p_target, x.property_id, x.role, true, x.started_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.role in ('enquirer', 'open_home_attendee', 'viewing') and x.is_current
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null;
  update public.crm_contacts t set card_doc_id = d.card_doc_id from public.crm_contacts d where t.id = p_target and d.id = p_dup and t.card_doc_id is null and public.person_card_fits(p_target, d.card_doc_id);
end $$;

create function public.person_join_take(p_link uuid) returns void language plpgsql set search_path = public as $$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = any (who) or (l.source = 'lead' and x.id = l.source_id)
          or x.id in (select y.lead_id from public.lead_people y where y.contact_id = any (who) or y.id = l.source_id) for no key update nowait;
        perform 1 from public.lead_people where contact_id = any (who) or id = l.source_id for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;   -- 086's, moved by 097's person_join_rest
      end if;
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      if exists (select 1 from (select pg_try_advisory_xact_lock(hashtext('lw0-person:' || k.v)) as got from (
              select m.value_norm as v from public.crm_contact_methods m where m.contact_id = any (who || them) and m.kind = 'email'
              union select lower(trim(y.email)) from public.agreement_people y where l.source = 'agreement_people' and y.id = l.source_id and trim(coalesce(y.email, '')) <> ''
              union select lower(trim(x.email)) from public.property_people x where x.id = any (pps) and trim(coalesce(x.email, '')) <> ''
              union select pid::text || ':' || public.norm_name(nm) where pid is not null and trim(coalesce(nm, '')) <> '') k offset 0) q where not q.got) then
        raise exception using errcode = 'lock_not_available', message = 'An email is busy';
      end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.person_links; target uuid;
  no boolean := false;   -- 083
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_same then perform pg_advisory_xact_lock(hashtext('person-same')); end if;   -- 083: one join at a time, before anything is read: two taps at once can't deadlock, and the second sees what the first did
  if p_same then perform public.person_join_take(p_link); end if;   -- 099: then everything written below, 083's takes included, at once and without waiting
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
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
      perform public.person_join_carry(l.contact_id, target);   -- 099: their tags, interests and picture, before their links end, whatever the question came from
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
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_archive(p_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare c public.crm_contacts; src text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact for update;
  if c.id is null then raise exception 'Person not found'; end if;
  if c.archived_at is not null then raise exception 'Already archived'; end if;
  select x.source into src from public.person_links x where x.contact_id = c.id and x.source not in ('lead', 'lead_person') order by x.created_at limit 1;
  if src is not null then raise exception '%', case src when 'property_people' then 'They are on a property file, so they stay' when 'agreement_people' then 'They are on an agreement, so they stay'
    when 'offer_signer' then 'They are on an offer, so they stay' when 'prelisting' then 'They are on a Questions before we meet, so they stay' when 'lawyer_link' then 'They are a lawyer on a file, so they stay'
    else 'They are on The Quiet List, so they stay' end; end if;
  if exists (select 1 from public.property_people x where x.contact_id = c.id) then raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.crm_property_links x join public.properties pr on pr.id = x.property_id where x.contact_id = c.id and x.is_current and not pr.profile_only and x.role not in ('enquirer', 'open_home_attendee', 'viewing')) then raise exception 'They are on a property file, so they stay'; end if;
  if exists (select 1 from public.aml_files x where x.contact_id = c.id) then raise exception 'They have an AML file, so they stay'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.became_file_at is null and (l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id))) then
    raise exception 'They have an open goal. Close it first'; end if;
  if exists (select 1 from public.leads l where l.status = 'open' and l.told_by_contact_id = c.id) then raise exception 'They told you about an open lead, so they stay'; end if;
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = c.id;
  return (select jsonb_build_object('id', x.id, 'archived_at', x.archived_at) from public.crm_contacts x where x.id = c.id);
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_get(p_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
    'changes_total', (select count(*) from public.crm_contact_changes y where y.contact_id = c.id))   -- 072
    || jsonb_build_object('tags', public.person_tags_json(c.id), 'interests', public.person_interests_json(c.id), 'card_doc_id', public.person_card_doc(c.id));   -- 099
end $$;

CREATE OR REPLACE FUNCTION public.contact_change_group(p_what text, p_target uuid, p_before jsonb, p_after jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $$
  select case when p_what in ('names', 'temperature', 'how_met', 'consent', 'notes') then p_what
    when p_what = 'want' then 'want:' || coalesce(p_after->>'type', p_before->>'type', '')
    when p_what like 'method%' then 'method:' || coalesce(p_target::text, '')
    when p_what like 'owns%' then 'owns:' || coalesce(p_target::text, '')
    when p_what like 'tag%' then 'tag:' || coalesce(p_target::text, '')   -- 099
    when p_what like 'interest%' then 'interest:' || coalesce(p_target::text, '')   -- 099
    when p_what = 'picture' then p_what   -- 099
    when p_what like 'around%' then 'around:' || coalesce(p_target::text, '') end
$$;

CREATE OR REPLACE FUNCTION public.contact_change_state(p_contact uuid, p_what text, p_target uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
    when p_what like 'tag%' then coalesce((select jsonb_build_object('tag_id', t.id, 'name', t.name) from public.crm_contact_tags x join public.crm_tags t on t.id = x.tag_id where x.contact_id = p_contact and x.tag_id = p_target), '{}'::jsonb)   -- 099
    when p_what = 'picture' then jsonb_build_object('card_doc_id', c.card_doc_id)   -- 099
    when p_what like 'owns%' or p_what like 'interest%' then (select case when x.contact_id = p_contact then public.contact_own_state(x.id) else '{}'::jsonb end from (select p_target as id) q left join public.crm_property_links x on x.id = q.id)   -- 099: interest
    when p_what like 'around%' then coalesce((select to_jsonb(r) from public.crm_relationships r where r.id = p_target and p_contact in (r.from_contact_id, r.to_contact_id)), '{}'::jsonb)
  end;
end $$;

CREATE OR REPLACE FUNCTION public.contact_change_fits(ch crm_contact_changes)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
    when 'tag_add' then s <> '{}'::jsonb   -- 099
    when 'tag_remove' then s = '{}'::jsonb   -- 099
    when 'interest_add' then s <> '{}'::jsonb and s = a   -- 099
    when 'interest_remove' then s = '{}'::jsonb   -- 099
    when 'around_add' then s <> '{}'::jsonb
    when 'around_remove' then s = '{}'::jsonb
    else s = a end;
end $$;

CREATE OR REPLACE FUNCTION public.contact_change_can_undo(p_change uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
  if ch.what = 'tag_remove' and not exists (select 1 from public.crm_tags t where t.id = ch.target) then return false; end if;   -- 099
  if ch.what = 'interest_remove' and (not exists (select 1 from public.properties pr where pr.id::text = ch.before->>'property_id' and btrim(pr.address) <> '') or public.property_is_removed((ch.before->>'property_id')::uuid)   -- 099
       or exists (select 1 from public.crm_property_links y where y.contact_id = ch.contact_id and y.property_id::text = ch.before->>'property_id' and y.role = ch.before->>'role')) then return false; end if;   -- 099
  if ch.what = 'picture' and ch.before->>'card_doc_id' is not null and not public.person_card_fits(ch.contact_id, (ch.before->>'card_doc_id')::uuid) then return false; end if;   -- 099
  return true;
end $$;

CREATE OR REPLACE FUNCTION public.agent_person_change_undo(p_change uuid, p_confirm boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
  if ch.what in ('owns_remove', 'interest_remove') then perform 1 from public.properties where id = (b->>'property_id')::uuid for key share; end if;   -- 099: the home a link goes back to: one being joined into another (097) finishes first, so the checks below read what it left. Before the person's rows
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
  elsif ch.what = 'tag_add' then   -- 099
    delete from public.crm_contact_tags where contact_id = c.id and tag_id = ch.target;   -- 099
  elsif ch.what = 'tag_remove' then   -- 099
    if not exists (select 1 from public.crm_tags t where t.id = ch.target) then raise exception 'That tag is not there now'; end if;   -- 099
    insert into public.crm_contact_tags (contact_id, tag_id) values (c.id, ch.target) on conflict do nothing;   -- 099
  elsif ch.what = 'interest_add' then   -- 099
    if b = '{}'::jsonb then delete from public.crm_property_links where id = ch.target and contact_id = c.id and role in ('enquirer', 'open_home_attendee', 'viewing');   -- 099
    else update public.crm_property_links set started_on = (b->>'started_on')::date, ended_on = (b->>'ended_on')::date, is_current = (b->>'is_current')::boolean where id = ch.target and contact_id = c.id and role in ('enquirer', 'open_home_attendee', 'viewing'); end if;   -- 099
  elsif ch.what = 'interest_remove' then   -- 099
    if exists (select 1 from public.crm_property_links y where y.id = ch.target or (y.contact_id = c.id and y.property_id::text = b->>'property_id' and y.role = b->>'role')) then raise exception 'They already have this'; end if;   -- 099
    if not exists (select 1 from public.properties pr where pr.id::text = b->>'property_id') then raise exception 'That home is not on record now'; end if;   -- 099
    if public.property_is_removed((b->>'property_id')::uuid) then raise exception 'That address is a property file in Removed'; end if;   -- 099: first, as a file in Removed has given its address up
    if not exists (select 1 from public.properties pr where pr.id::text = b->>'property_id' and btrim(pr.address) <> '') then raise exception 'That home has no address on record now. Add it again under Interested in'; end if;   -- 099
    insert into public.crm_property_links select * from jsonb_populate_record(null::public.crm_property_links, b || jsonb_build_object('updated_at', now()));   -- 099
  elsif ch.what = 'picture' then   -- 099
    if b->>'card_doc_id' is not null and not public.person_card_fits(c.id, (b->>'card_doc_id')::uuid) then raise exception 'That picture is not with them now'; end if;   -- 099
    update public.crm_contacts set card_doc_id = (b->>'card_doc_id')::uuid where id = c.id;   -- 099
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

create or replace function public.agent_person_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.crm_contacts; g public.crm_contacts; kept jsonb; moved jsonb; words text; l public.person_links; ld uuid; i int := 0; r record; best text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  places jsonb; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform pg_advisory_xact_lock(hashtext('person-same'));   -- 083: one join of people at a time, taken before any row
  perform public.double_take('person', p_keep, p_go);
  back := public.double_ready('person', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.crm_contacts where id = p_keep; select * into g from public.crm_contacts where id = p_go;
  moved := public.double_moving('person', p_go);
  kept := jsonb_build_object('record', to_jsonb(k) - 'custom' - 'external_ids',
    'methods', (select jsonb_agg(to_jsonb(x)) from public.crm_contact_methods x where x.contact_id = p_keep), 'places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_keep),
    'tags', (select jsonb_agg(x.tag_id) from public.crm_contact_tags x where x.contact_id = p_keep),
    'shared_goals', (select jsonb_agg(to_jsonb(x)) from public.lead_people x where x.contact_id = p_keep and x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go)),
    'their_places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_go));
  words := public.person_join_words(p_go, p_keep);
  select coalesce(jsonb_agg(jsonb_build_object('p', x.property_id, 'r', x.role, 'on', case when y.id is null then x.is_current when y.is_current then true else x.is_current and (coalesce(x.source, '') not in ('lead', 'relab_tim') or coalesce(y.source, '') in ('lead', 'relab_tim')) end,
      'started', least(x.started_on, y.started_on), 'ended', case when y.id is null then x.ended_on else y.ended_on end, 'notes', coalesce(nullif(y.notes, ''), x.notes), 'source', coalesce(y.source, x.source))), '[]'::jsonb) into places
    from public.crm_property_links x left join public.crm_property_links y on y.contact_id = p_keep and y.property_id = x.property_id and y.role = x.role where x.contact_id = p_go;
  places := (select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(places) e where e->>'r' not in ('enquirer', 'open_home_attendee', 'viewing'));   -- 099: an interest in a home goes with person_join_carry, below

  insert into public.crm_contact_methods as t (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
    select p_keep, x.kind, x.label, x.value, x.value_norm, false, x.opted_out_at, x.bounced_at, x.source, x.got, x.found_where, x.found_on from public.crm_contact_methods x where x.contact_id = p_go
    on conflict (contact_id, kind, value_norm) do update set opted_out_at = coalesce(t.opted_out_at, excluded.opted_out_at), bounced_at = coalesce(t.bounced_at, excluded.bounced_at) where (t.opted_out_at is null and excluded.opted_out_at is not null) or (t.bounced_at is null and excluded.bounced_at is not null);
  update public.crm_contact_methods t set got = x.got from public.crm_contact_methods x where t.contact_id = p_keep and x.contact_id = p_go and t.kind = 'email' and x.kind = 'email' and t.value_norm = x.value_norm and t.got = 'found' and x.got is distinct from 'found';
  update public.crm_contact_methods t set opted_out_at = (select min(z.opted_out_at) from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone'))   -- a mobile kept as a phone is one number
   where t.contact_id = p_keep and t.kind in ('mobile', 'phone') and t.opted_out_at is null and exists (select 1 from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone') and z.opted_out_at is not null);
  update public.crm_contact_methods t set is_primary = true where t.id in (select distinct on (case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end) x.id from public.crm_contact_methods x where x.contact_id = p_keep
     and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.is_primary and (z.kind = x.kind or (z.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone'))))
     and x.kind in ('email', 'mobile', 'phone') order by case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end, x.created_at, x.id);

  best := case when array_position(array['lead', 'contact', 'customer', 'client'], g.relationship) > array_position(array['lead', 'contact', 'customer', 'client'], k.relationship) then g.relationship else k.relationship end;
  update public.crm_contacts set
    display_name = coalesce(nullif(btrim(k.display_name), ''), g.display_name, ''), first_name = coalesce(nullif(btrim(k.first_name), ''), g.first_name), last_name = coalesce(nullif(btrim(k.last_name), ''), g.last_name),
    preferred_name = coalesce(nullif(btrim(k.preferred_name), ''), g.preferred_name), legal_name = coalesce(nullif(btrim(k.legal_name), ''), g.legal_name), salutation = coalesce(nullif(btrim(k.salutation), ''), g.salutation),
    organisation_name = coalesce(nullif(btrim(k.organisation_name), ''), g.organisation_name), lead_source = coalesce(nullif(btrim(k.lead_source), ''), g.lead_source), primary_agent_email = coalesce(nullif(btrim(k.primary_agent_email), ''), g.primary_agent_email),
    summary = coalesce(nullif(btrim(k.summary), ''), g.summary), lockedon_client_id = coalesce(nullif(btrim(k.lockedon_client_id), ''), g.lockedon_client_id),
    how_met = coalesce(k.how_met, g.how_met), met_on = case when k.how_met is null then g.met_on else k.met_on end, how_met_note = case when k.how_met is null then g.how_met_note else k.how_met_note end,
    last_contacted_at = greatest(k.last_contacted_at, g.last_contacted_at), contact_since = least(k.contact_since, g.contact_since), relationship = best,
    status = case when 'deceased' in (g.status, k.status) then 'deceased' when 'do_not_contact' in (g.status, k.status) then 'do_not_contact' else k.status end,
    external_ids = coalesce(g.external_ids, '{}'::jsonb) || coalesce(k.external_ids, '{}'::jsonb),
    notes = case when words = '' then k.notes else concat_ws(E'\n', nullif(k.notes, ''), 'From the record joined on ' || dt || ': ' || rtrim(words, '. ') || '.') end
   where id = p_keep;

  perform public.person_carry_no(p_go, p_keep);

  for i in 1 .. 50 loop
    update public.area_reports x set sent_prev = y.sent_prev from public.area_reports y
     where x.contact_id in (p_go, p_keep) and y.contact_id in (p_go, p_keep) and y.sent_at = x.sent_prev and y.sent_at < x.sent_at and y.sent_prev is distinct from x.sent_prev;
    exit when not found;
  end loop;
  update public.area_reports x set sent_prev = greatest(x.sent_prev, (select max(v.at) from (select k.last_contacted_at union all select g.last_contacted_at
      union all select z.sent_prev from public.area_reports z where z.contact_id in (p_go, p_keep)) v(at)
     where v.at < x.sent_at and not exists (select 1 from public.area_reports y where y.contact_id in (p_go, p_keep) and y.sent_at = v.at)))
   where x.contact_id in (p_go, p_keep) and x.sent_at is not null;
  perform public.person_join_rest(null, p_go, p_keep);
  perform public.person_join_carry(p_go, p_keep);   -- 099: and as "Same person" does it: the homes they were interested in (the later date), and the picture picked for them, now its photo has come across
  loop
    i := i + 1; if i > 2000 then raise exception 'Too much on this record to join'; end if;
    select * into l from public.person_links where contact_id = p_go order by case when source in ('lead', 'lead_person') then 1 else 0 end, created_at, id limit 1; exit when not found;
    update public.person_links set doubt = coalesce(doubt, 'Joined by Tim'), doubt_contact_id = p_keep where id = l.id;
    perform public.agent_person_link_resolve(l.id, true);
    if l.doubt is not null and (l.doubt_contact_id <> p_keep or l.doubt like 'This name looks like more than one person%') then   -- 083: one that asks him to split a name stays
      update public.person_links set matched_by = l.matched_by, doubt = l.doubt, doubt_contact_id = nullif(l.doubt_contact_id, p_keep), resolved_at = null, resolved_by = null where id = l.id and contact_id = p_keep; end if;
  end loop;
  for ld in select x.lead_id from public.lead_people x where x.contact_id = p_go union select x.id from public.leads x where x.contact_id = p_go loop perform public.lead_person_join(ld, p_go, p_keep); end loop;
  for ld in select x.id from public.leads x where x.contact_id = p_keep loop perform public.lead_stamp_connected(ld); end loop;
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = me, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep) and doubt not like 'This name looks like more than one person%';
  update public.person_links set doubt_contact_id = null, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep);   -- 083: the one that asks him to split a name, asking about nobody else
  update public.person_links set doubt_contact_id = p_keep, updated_at = now() where doubt_contact_id = p_go;
  update public.first_visit_people x set contact_id = p_keep where x.contact_id = p_go and not exists (select 1 from public.first_visit_people y where y.first_visit_id = x.first_visit_id and y.contact_id = p_keep);
  update public.property_people set contact_id = p_keep where contact_id = p_go;
  update public.agreement_people x set contact_id = p_keep where x.contact_id = p_go and x.signed_at is null and exists (select 1 from public.agreements a where a.id = x.agreement_id and a.status = 'draft');
  update public.qa_answers set contact_id = p_keep where contact_id = p_go;
  update public.ql_listings set vendor_contact_id = p_keep where vendor_contact_id = p_go;
  update public.report_signups set contact_id = p_keep where contact_id = p_go;
  for r in select x.* from jsonb_to_recordset(places) x(p uuid, r text, "on" boolean, started date, ended date, notes text, source text) loop
    insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source) values (p_keep, r.p, r.r, r."on", r.started, case when r."on" then null else coalesce(r.ended, current_date) end, r.notes, r.source)
    on conflict (contact_id, property_id, role) do update set is_current = excluded.is_current, started_on = excluded.started_on, ended_on = excluded.ended_on, notes = excluded.notes;
  end loop;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_go and is_current;
  update public.crm_contacts set archived_at = coalesce(archived_at, now()), status = 'archived', archived_by = null,
    notes = case when archived_at is null then concat_ws(E'\n', nullif(notes, ''), 'Joined to another record by Tim on ' || dt) else notes end,
    custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_keep, 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'status', g.status, 'moved', moved, 'kept_before', kept))
   where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(p_keep));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;

create or replace function public.agent_home_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; kp public.properties; gp public.properties; moved jsonb; formal boolean; r record; pin jsonb; lk uuid; n int; k0 text; k1 text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); held boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('home', p_keep, p_go);
  back := public.double_ready('home', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into kp from public.properties where id = p_keep; select * into gp from public.properties where id = p_go;
  formal := public.property_remove_block(p_keep) <> '';
  moved := public.double_moving('home', p_go);
  held := public.home_holds(p_keep, 'appointment');   -- read once, before anything moves
  perform set_config('app.home_join', 'on', true);
  update public.property_documents set property_id = p_keep where property_id = p_go;
  perform set_config('app.home_join', 'off', true);
  update public.appraisal_views set property_id = p_keep where property_id = p_go and status <> 'sent';
  update public.record_shelf set kept = kept - 'with_property' where kind = 'appraisal' and record_id in (select v.id from public.appraisal_views v where v.property_id = p_keep) and kept->>'with_property' = p_go::text;
  if not held and public.home_appointment_off(p_keep, p_go) = '' then update public.prelistings set property_id = p_keep where property_id = p_go; end if;
  select coalesce(max(x.position), 0) into n from public.property_people x where x.property_id = p_keep;
  for r in select x.id, x.role from public.property_people x where x.property_id = p_go and x.role <> 'former' and not public.home_person_there(p_keep, x.id) order by x.position, x.id loop
    n := n + 1; select x.id into lk from public.person_links x where x.source = 'property_people' and x.source_id = r.id;
    pin := public.contact_pin(lk);
    update public.property_people set property_id = p_keep, position = n, role = case when formal then 'contact' else r.role end where id = r.id;
    perform public.contact_unpin(pin, (select x.contact_id from public.person_links x where x.id = lk));
  end loop;
  update public.person_links x set property_id = p_keep, updated_at = now() where x.property_id = p_go
     and not (x.source = 'property_people' and exists (select 1 from public.property_people y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'prelisting' and exists (select 1 from public.prelistings y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'agreement_people' and exists (select 1 from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = x.source_id and a.property_id = p_go));
  update public.crm_property_links y set started_on = case when y.is_current then greatest(y.started_on, x.started_on) else x.started_on end, is_current = true, ended_on = null from public.crm_property_links x   -- 099: someone interested in both, the same how: one interest, the later date
   where x.property_id = p_go and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing') and y.property_id = p_keep and y.contact_id = x.contact_id and y.role = x.role;   -- 099
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
    select x.contact_id, p_keep, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.property_id = p_go on conflict (contact_id, property_id, role) do nothing;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = p_go and is_current;
  update public.leads set property_id = p_keep, place = left(btrim(kp.address), 300), became_file_at = case when not kp.profile_only and became_file_at is null and status = 'open' then now() else became_file_at end where property_id = p_go;
  update public.crm_tasks set property_id = p_keep where property_id = p_go;
  update public.crm_communication_links x set property_id = p_keep where x.property_id = p_go
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = p_keep and y.contact_id is not distinct from x.contact_id and y.role = x.role);
  update public.crm_profiles set property_id = p_keep where property_id = p_go;
  update public.qa_answers x set property_id = p_keep, source_ref = case when x.source_ref = p_go then p_keep else x.source_ref end where x.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x.question_key and y.contact_id is not distinct from x.contact_id)
     and (x.question_key <> 'wd_in_mind' or x.by_vendor or x.id in (select (public.buyers_words_row(p_go, q.who)).id from (select null::uuid who union all select y.id from public.property_people y where y.property_id in (p_go, p_keep) and y.role <> 'former') q))
     and not (x.source_ref = p_go and exists (select 1 from public.qa_answers y where y.question_key = x.question_key and y.source = x.source and y.source_ref = p_keep));   -- 085: the words its page shows, not older ones beneath them, nor a second answer kept under the home itself
  for r in select a.id, vp.first_visit_id fv, g.id gid, g.property_id gp, g.contact_id gc, btrim(g.email) ge, public.norm_name(g.legal_name) gn from public.qa_answers a
             left join public.first_visit_people vp on vp.id = a.source_ref left join public.property_people g on g.id = coalesce(vp.property_person_id, a.source_ref)
            where a.property_id = p_keep and a.question_key = 'wd_in_mind' and not a.by_vendor
              and (g.property_id = p_go or exists (select 1 from public.first_visits f where f.property_id = p_go and f.id in (vp.first_visit_id, a.source_ref))) order by a.answered_at desc, a.id loop
    lk := case when r.gp = p_keep then r.gid else (select k.id from public.property_people k where k.property_id = p_keep and k.role <> 'former' and ((r.gc is not null and k.contact_id = r.gc) or (r.ge <> '' and lower(btrim(k.email)) = lower(r.ge))
       or (r.gn <> '' and public.norm_name(k.legal_name) = r.gn and (r.ge = '' or btrim(k.email) = ''))) order by k.position, k.id limit 1) end;
    if (public.buyers_words_row(p_keep, lk)).id is not null then
      update public.qa_answers set property_id = p_go where id = r.id;
    else
      update public.qa_answers y set source_ref = null from public.qa_answers a where a.id = r.id and y.id <> r.id and y.question_key = a.question_key and y.source = a.source and y.source_ref = coalesce(lk, p_keep) and y.property_id is distinct from p_keep;
      update public.qa_answers set source_ref = coalesce(lk, p_keep) where id = r.id;
    end if;
  end loop;
  update public.area_reports set property_id = p_keep, gave = '{}'::jsonb where property_id = p_go;
  k0 := public.sales_prop_key(gp.address); k1 := public.sales_prop_key(kp.address);
  if k0 is not null and k1 is not null and k0 <> k1 and not exists (select 1 from public.properties o where o.id <> p_go and public.sales_prop_key(o.address) = k0) then update public.property_notes set prop_key = k1 where prop_key = k0; end if;
  if gp.profile_only then update public.properties set profile_only = false where id = p_go; end if;
  perform public.agent_property_shelve(p_go, 'remove');
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = null where id = $1 and replaced_by = $2' using p_keep, p_go;
    execute 'update public.properties set replaced_by = $1 where id = $2 or replaced_by = $2' using p_keep, p_go;   -- and one that went before follows on, so there is never a chain
  end if;
  update public.record_shelf set kept = kept || jsonb_build_object('joined_to', p_keep, 'joined_address', btrim(kp.address), 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'profile_only', gp.profile_only, 'notes_key', k0, 'moved', moved)) where kind = 'property' and record_id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', btrim(kp.address));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;

create or replace function public.agent_goal_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.leads; g public.leads; moved jsonb; o text[] := '{}'; t public.crm_tasks; w public.crm_profiles; nt text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'); me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('goal', p_keep, p_go);
  back := public.double_ready('goal', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.leads where id = p_keep; select * into g from public.leads where id = p_go;
  moved := public.double_moving('goal', p_go);
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  update public.lead_people x set lead_id = p_keep, connect_first = false where x.lead_id = p_go and not exists (select 1 from public.lead_people y where y.lead_id = p_keep and y.contact_id = x.contact_id);
  update public.crm_communication_links set lead_id = p_keep where lead_id = p_go;
  update public.property_notes set lead_id = p_keep where lead_id = p_go;
  update public.report_signups set lead_id = p_keep where lead_id = p_go;
  update public.area_reports set lead_id = p_keep where lead_id = p_go;
  select * into w from public.crm_profiles x where x.lead_id = p_go;
  if found then
    if not exists (select 1 from public.crm_profiles x where x.lead_id = p_keep) then update public.crm_profiles set lead_id = p_keep where id = w.id;
    elsif public.want_words(w) <> '' then o := o || ('what they want: ' || public.want_words(w)); end if;
  end if;
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if public.lead_source_read(k.source, k.came_from) <> public.lead_source_read(g.source, g.came_from) then o := o || ('source: ' || public.contact_how_word(public.lead_source_read(g.source, g.came_from))); end if;   -- 099: as each one reads, a sales report goal by its words
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  update public.leads set source = case when public.lead_source_read(k.source, k.came_from) is not null then k.source when g.source is null and btrim(k.came_from) = '' then null else public.lead_source_read(g.source, g.came_from) end,   -- 099
    signs = public.lead_signs_in(to_jsonb(k.signs || g.signs)) where id = p_keep;   -- 099
  update public.leads set notes = nt, said = case when btrim(k.said) = '' then g.said else k.said end, came_from = case when btrim(k.came_from) = '' then g.came_from else k.came_from end,
    link = case when btrim(k.link) = '' then g.link else k.link end, told_by = case when btrim(k.told_by) = '' and k.told_by_contact_id is null then g.told_by else k.told_by end,
    told_by_contact_id = case when btrim(k.told_by) = '' or k.told_by_contact_id is not null then coalesce(k.told_by_contact_id, g.told_by_contact_id) else null end,
    place = case when btrim(k.place) = '' then g.place else k.place end, card_doc_id = coalesce(k.card_doc_id, g.card_doc_id),
    lockedon_added_at = least(k.lockedon_added_at, g.lockedon_added_at), became_file_at = least(k.became_file_at, g.became_file_at) where id = p_keep;
  perform public.lead_stamp_connected(p_keep);
  perform public.area_report_mark(p_keep); perform public.area_report_mark(p_go);   -- 086: "Prospective seller" goes with the reports
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'joined', closed_note = 'Joined to the goal you kept, on ' || dt,
    joined = jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'moved', moved, 'kept_before', to_jsonb(k)) where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(k.contact_id));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;

create function public.agent_lead_sources(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare e jsonb; ids uuid[] := '{}'; srcs text[] := '{}'; x uuid; s text; n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) = 0 then raise exception 'Nothing to save'; end if;
  if jsonb_array_length(p) > 500 then raise exception 'That is too many at once'; end if;
  for e in select * from jsonb_array_elements(p) loop
    if jsonb_typeof(e) <> 'object' then raise exception 'Nothing to save'; end if;
    begin x := (e->>'id')::uuid; exception when others then raise exception 'Lead not found'; end;
    s := public.lead_source_in(e->>'source');
    if x is null then raise exception 'Lead not found'; end if;
    if s is null then raise exception 'Choose where it came from'; end if;
    if x = any (ids) then raise exception 'The same lead is there twice'; end if;
    ids := ids || x; srcs := srcs || s;
  end loop;
  perform 1 from public.leads l where l.id = any (ids) order by l.id for update;
  if (select count(*) from public.leads l where l.id = any (ids)) <> cardinality(ids) then raise exception 'Lead not found'; end if;
  update public.leads l set source = q.s from (select unnest(ids) i, unnest(srcs) s) q where l.id = q.i and l.source is null;
  get diagnostics n = row_count;
  return jsonb_build_object('saved', n, 'kept', cardinality(ids) - n);
end $$;

create function public.agent_tags() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'people', (select count(*) from public.crm_contact_tags x join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
      where x.tag_id = t.id)) order by lower(t.name), t.id), '[]'::jsonb) from public.crm_tags t);
end $$;
create function public.agent_person_tag(p_contact uuid, p_name text, p_on boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare nm text; fo text; t public.crm_tags; n int; j jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  nm := public.crm_tag_clean(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]]', ' ', 'g')); fo := public.crm_tag_fold(nm);
  if nm = '' then raise exception 'Type the tag'; end if;
  if length(nm) > 40 then raise exception 'That is too long (40 characters at most)'; end if;
  perform public.contact_take(p_contact, false, '{}', '{}', 'crm-tag:' || fo);
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  select * into t from public.crm_tags x where public.crm_tag_fold(x.name) = fo;
  if coalesce(p_on, true) then
    if t.id is null then insert into public.crm_tags (name) values (nm) returning * into t; end if;
    insert into public.crm_contact_tags (contact_id, tag_id) values (p_contact, t.id) on conflict do nothing;
    get diagnostics n = row_count;
    j := jsonb_build_object('tag_id', t.id, 'name', t.name);
    if n > 0 then perform public.contact_change_put(p_contact, 'tag_add', t.id, 'Tag added: ' || t.name, '{}'::jsonb, j); end if;
  else
    if t.id is not null then delete from public.crm_contact_tags where contact_id = p_contact and tag_id = t.id; get diagnostics n = row_count; else n := 0; end if;
    if n > 0 then perform public.contact_change_put(p_contact, 'tag_remove', t.id, 'Tag taken off: ' || t.name, jsonb_build_object('tag_id', t.id, 'name', t.name), '{}'::jsonb); end if;
  end if;
  return jsonb_build_object('tag', case when t.id is not null then jsonb_build_object('id', t.id, 'name', t.name) end, 'on', coalesce(p_on, true), 'changed', n > 0, 'tags', public.person_tags_json(p_contact));
end $$;

create function public.agent_person_interest(p_contact uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.crm_property_links; rl text; d date; pid uuid; hid uuid; ad text := ''; lk uuid; ob jsonb; nb jsonb; o record; w text;
  today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  if coalesce(public.contact_bool(p, 'remove'), false) then
    begin lk := (p->>'id')::uuid; exception when others then raise exception 'Not found'; end;
    perform public.contact_take(p_contact, true);
    select * into x from public.crm_property_links where id = lk and contact_id = p_contact and role in ('enquirer', 'open_home_attendee', 'viewing');
    if x.id is null then raise exception 'Not found'; end if;
    ob := public.contact_own_state(x.id);
    delete from public.crm_property_links where id = x.id and contact_id = p_contact;
    perform public.contact_change_put(p_contact, 'interest_remove', x.id, 'No longer listed as interested in: ' || public.contact_lbl((select address from public.properties where id = x.property_id)), ob, '{}'::jsonb);
    return jsonb_build_object('removed', x.id, 'interests', public.person_interests_json(p_contact));
  end if;
  rl := case p->>'how' when 'enquired' then 'enquirer' when 'open_home' then 'open_home_attendee' when 'viewing' then 'viewing' end;
  if rl is null then raise exception 'Choose how they were interested'; end if;
  if coalesce(p->>'on', '') = '' then d := today; else
    if p->>'on' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;
    begin d := (p->>'on')::date; exception when others then raise exception 'Check the date'; end;
  end if;
  if d > today then raise exception 'That date has not come yet'; end if;
  if nullif(p->>'property_id', '') is not null then
    begin pid := (p->>'property_id')::uuid; exception when others then raise exception 'Property not found'; end;
    if not exists (select 1 from public.properties where id = pid) then raise exception 'Property not found'; end if;
  else
    if nullif(p->>'for_sale_id', '') is not null then
      begin hid := (p->>'for_sale_id')::uuid; exception when others then raise exception 'That home for sale is not there now'; end;
      select h.address || case when coalesce(btrim(h.suburb), '') <> '' and position(lower(btrim(h.suburb)) in lower(h.address)) = 0 then ', ' || btrim(h.suburb) else '' end into ad
        from public.for_sale_homes h where h.id = hid;
      if ad is null then raise exception 'That home for sale is not there now'; end if;
    else ad := p->>'address'; end if;
    ad := public.lead_addr(ad);
    if length(ad) < 3 then raise exception 'Add the address'; end if;
    if not exists (select 1 from public.properties q where lower(public.lead_addr(q.address)) = lower(ad)) and not coalesce(public.contact_bool(p, 'different'), false) then
      select q.id, q.address, public.property_is_removed(q.id) gone into o from public.properties q where q.address <> '' and public.appraisal_addr_same(q.address, ad) order by public.property_is_removed(q.id), q.created_at limit 1;
      if o.id is not null and o.gone then raise exception 'That address is a property file in Removed'; end if;
      if o.id is not null then raise exception 'That address looks like one on record as "%". Choose it, or say it is a different property', o.address using detail = 'property:' || o.id; end if;
    end if;
    select q.property_id into pid from public.lead_property_for(ad) q;
  end if;
  perform 1 from public.properties where id = pid for key share;   -- a home being joined into another (097) finishes first, so the check below reads what it left. Before the person's rows
  if public.property_is_removed(pid) then raise exception 'That address is a property file in Removed'; end if;
  if not exists (select 1 from public.properties where id = pid and btrim(address) <> '') then raise exception 'That home has no address on record now. Choose it again'; end if;   -- "Use that record" has just emptied it, or the page is an old one
  perform public.contact_take(p_contact, true);
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  select public.contact_own_state(z.id) into ob from public.crm_property_links z where z.contact_id = p_contact and z.property_id = pid and z.role = rl;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, source) values (p_contact, pid, rl, true, d, 'tim')
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null
  returning id into lk;
  nb := public.contact_own_state(lk);
  if nb is distinct from coalesce(ob, '{}'::jsonb) then
    w := case p->>'how' when 'enquired' then 'enquired' when 'open_home' then 'open home' else 'private viewing' end;
    perform public.contact_change_put(p_contact, 'interest_add', lk, case when ob is null then 'Interested in: ' else 'Interest changed: ' end || public.contact_lbl((select address from public.properties where id = pid))
      || ' (' || w || ', ' || public.contact_day((nb->>'started_on')::date) || ')', coalesce(ob, '{}'::jsonb), nb);
  end if;
  return jsonb_build_object('id', lk, 'property_id', pid, 'on', nb->>'started_on', 'interests', public.person_interests_json(p_contact));
end $$;

create function public.agent_person_card(p_contact uuid, p_doc uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; d public.property_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform public.contact_take(p_contact, false);
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if p_doc is not null then
    select * into d from public.property_documents where id = p_doc;
    if d.id is null or d.archived_at is not null then raise exception 'Picture not found'; end if;
    if d.thumb_path is null or d.kind is null or d.kind not in ('Photo', 'Post or listing screenshot') then raise exception 'Choose a photo or a screenshot'; end if;
    if not public.person_card_fits(c.id, d.id) then raise exception 'That picture is not filed with them'; end if;
  end if;
  if c.card_doc_id is distinct from p_doc then
    update public.crm_contacts set card_doc_id = p_doc where id = c.id;
    perform public.contact_change_put(c.id, 'picture', null, case when p_doc is null then 'Their picture taken off' else 'Their picture: ' || public.contact_lbl(coalesce(nullif(d.title, ''), d.name)) end,
      jsonb_build_object('card_doc_id', c.card_doc_id), jsonb_build_object('card_doc_id', p_doc));
  end if;
  return jsonb_build_object('id', c.id, 'card_doc_id', p_doc);
end $$;

create function public.agent_people_cards() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'relationship', c.relationship,
      'how_met', c.how_met, 'created_at', c.created_at, 'temperature', c.temperature, 'tags', public.person_tags_json(c.id), 'interests', public.person_interests_json(c.id), 'card_doc_id', public.person_card_doc(c.id),
      'homes', h.j, 'leads', g.j, 'find', concat_ws(' ', public.person_find_text(c.id), lower(c.notes), lower(h.t), lower(g.t))) order by lower(coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, '')), c.id), '[]'::jsonb)
    from public.crm_contacts c
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'role', x.role, 'is_current', x.is_current, 'profile_only', p.profile_only) order by x.is_current desc, x.created_at), '[]'::jsonb) j, string_agg(p.address, ' ') t
        from public.crm_property_links x join public.properties p on p.id = x.property_id
       where x.contact_id = c.id and x.role in ('owner', 'vendor', 'purchaser', 'landlord', 'tenant', 'occupier', 'trustee', 'executor') and btrim(p.address) <> '' and not public.property_is_removed(p.id)) h
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'address', p.address, 'property_id', l.property_id, 'profile_only', p.profile_only,
          'became_file_at', l.became_file_at, 'contact_id', l.contact_id, 'people', public.lead_people_json(l.id), 'card_doc_id', public.lead_card_doc(l.id))
          order by (l.status = 'open' and l.became_file_at is null) desc, l.created_at), '[]'::jsonb) j, string_agg(concat_ws(' ', l.place, p.address, l.came_from), ' ') t
        from public.leads l left join public.properties p on p.id = l.property_id
       where l.contact_id = c.id or l.id in (select lp.lead_id from public.lead_people lp where lp.contact_id = c.id)) g
   where c.archived_at is null
     and not (exists (select 1 from public.person_links x where x.contact_id = c.id)
              and not exists (select 1 from public.person_links x where x.contact_id = c.id and (x.property_id is null or not public.property_is_removed(x.property_id)))));
end $$;

revoke all on function public.agent_lead_sources(jsonb), public.agent_tags(), public.agent_person_tag(uuid, text, boolean), public.agent_person_interest(uuid, jsonb),
  public.agent_person_card(uuid, uuid), public.agent_people_cards() from public, anon;
grant execute on function public.agent_lead_sources(jsonb), public.agent_tags(), public.agent_person_tag(uuid, text, boolean), public.agent_person_interest(uuid, jsonb),
  public.agent_person_card(uuid, uuid), public.agent_people_cards() to authenticated;
revoke all on function public.crm_sources(), public.lead_sign_keys(), public.lead_signs_ok(text[]), public.crm_tag_clean(text), public.crm_tag_fold(text) from public, anon;
grant execute on function public.crm_sources(), public.lead_sign_keys(), public.lead_signs_ok(text[]), public.crm_tag_clean(text), public.crm_tag_fold(text) to authenticated, service_role;
revoke all on function public.lead_source_in(text), public.lead_signs_in(jsonb), public.lead_source_read(text, text), public.person_card_fits(uuid, uuid), public.person_card_doc(uuid),
  public.person_tags_json(uuid), public.person_interests_json(uuid), public.person_find_text(uuid), public.lead_tile_json(uuid),
  public.person_join_carry(uuid, uuid), public.person_join_take(uuid) from public, anon, authenticated;$mig$;

  -- ── applying 099 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg((to_jsonb(q) - 'source' - 'signs')::text, '|' order by q.id), '')) into x from public.leads q;
  out := out || 'no lead changed: ' || (x = leads_before) || '; ';
  out := out || 'every lead has no source and no signs yet: ' || (not exists (select 1 from public.leads where source is not null or signs <> '{}')) || '; ';
  select md5(coalesce(string_agg((to_jsonb(q) - 'card_doc_id')::text, '|' order by q.id), '')) into x from public.crm_contacts q;
  out := out || 'no person changed: ' || (x = people_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.crm_property_links q;
  out := out || 'no link to a home changed: ' || (x = links_before) || '; ';
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (replaced || tims || lists || inner_);
  out := out || 'no other function changed: ' || (x = fns_before) || '; ';
  out := out || 'the functions 099 makes are the ones named, none here before: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || lists || inner_)) = cardinality(tims || lists || inner_)
    and not exists (select 1 from unnest(string_to_array(fns_before, ',')) f where split_part(f, ':', 1) = any (tims || lists || inner_))) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || 'no trigger changed, the signed-record guards among them: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || 'no policy changed: ' || (x = pol_before) || '; ';
  for fnn in select jsonb_object_keys(was) loop
    select coalesce(p.proacl::text, '') into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    if x is distinct from acl_before->>fnn then out := out || upper(fnn) || ' GRANTS CHANGED; '; end if;
  end loop;
  -- "Same person" is 083's, line for line, but for the lines marked 099
  select string_agg(q.v, E'\n' order by q.i) into x from pg_proc p, regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure and q.v !~ '-- 099';
  out := out || 'the join is as 083 left it, but for two lines marked 099: ' || (md5(x) = was->>'agent_person_link_resolve' and (select count(*) = 2 from pg_proc p, regexp_split_to_table(p.prosrc, E'\n') v where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure and v ~ '-- 099')) || '; ';
  -- the three joins of the check for doubles are 097's, line for line, but for the lines marked 099
  select string_agg(p.proname || ':' || md5((select string_agg(q.v, E'\n' order by q.i) from regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where q.v !~ '^\s*--' and q.v !~ '-- 099')), ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';
  select string_agg(p.proname || ' ' || (select count(*) from regexp_split_to_table(p.prosrc, E'\n') v where v ~ '-- 099'), ', ' order by p.proname) into y from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';
  out := out || 'the three joins of doubles are as 097 left them, but for the two or three lines each marked 099: ' || (x = dbl_before and y = 'agent_goal_double_join 3, agent_home_double_join 2, agent_person_double_join 2') || '; ';
  -- a second run, or a join changed since 083, stops in words
  ok := true; begin execute $m2$do $guard$ begin
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is null then
    raise exception 'STOPPED: 099 goes on after 083 ("Same person" never loses a no), and 083 is not here. Nothing was changed. Put 083 on first, then 099';
  end if;
  if (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.agent_person_link_resolve(uuid,boolean)')) is distinct from '501e2fee05ad478c982b1d7bc99fd665' then
    raise exception 'STOPPED: agent_person_link_resolve is not the one 083 left, so 099 would undo a change to it. Nothing was changed. Read it again and put 099''s marked lines into it';
  end if;
  if to_regprocedure('public.person_join_rest(uuid,uuid,uuid)') is null then
    raise exception 'STOPPED: 099 goes on after 097 (the check for doubles), and 097 is not here. Nothing was changed. Put 097 on first, then 099';
  end if;
  if exists (select 1 from (values ('agent_person_double_join', '06f44a8468555540368ac159210fdee7'), ('agent_home_double_join', 'dc94219d4841d5512f27982ec17e6874'), ('agent_goal_double_join', '7b5664891f554a8f5b9885aadea9adb4')) v(f, h)
      where v.h is distinct from (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.' || v.f || '(uuid,uuid,text)'))) then
    raise exception 'STOPPED: a join in the check for doubles is not the one 097 left, so 099 would undo a change to it. Nothing was changed. Read it again and put 099''s marked lines into it';
  end if;
end $guard$;$m2$; ok := false; exception when others then ok := sqlerrm like 'STOPPED: agent_person_link_resolve is not the one 083 left%Nothing was changed%'; end;
  out := out || 'over a changed join it stops by itself: ' || coalesce(ok, false) || '; ';
  out := out || 'the replaced functions keep search path public: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (replaced) and not coalesce('search_path=public' = any (p.proconfig), false))) || '; ';
  out := out || 'Tim''s new functions: definer, search path public, signed-in only: ' || ((select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims))
    and not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || lists || inner_) and a.grantee = 0)) || '; ';
  out := out || 'each checks it is Tim first: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims) and p.prosrc !~ 'begin\s+if not public\.is_agent\(\)')) || '; ';
  out := out || 'the helpers open to nobody signed in: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_) and (has_function_privilege('authenticated', p.oid, 'EXECUTE') or has_function_privilege('anon', p.oid, 'EXECUTE')))) || '; ';
  out := out || 'the fixed lists: signed in and the service, not anon: ' || ((select bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE') and has_function_privilege('service_role', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (lists))) || '; ';
  -- live's API connection refuses an UPDATE or DELETE with no WHERE
  out := out || 'every update and delete in the new functions has a where: ' || (not exists (select 1 from pg_proc p, regexp_split_to_table(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), ';') s where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_)
      and s ~* '(^|\s)(update\s+public\.|delete\s+from)' and s !~* '\swhere\s')) || '; ';
  out := out || 'every source has its words: ' || (not exists (select 1 from unnest(public.crm_sources()) s where public.contact_how_word(s) = 'Not noted') and cardinality(public.crm_sources()) = 12 and public.contact_how_word('letter') = 'Golden Letters') || '; ';

  perform set_config('request.jwt.claims', agent, true);
  select count(*) into props_n from public.properties where not profile_only;

  -- ── sources and signs on a lead ──
  j := public.agent_lead_create('{"kind":"seller","place":"RB over the road from the hall","source":"letter","signs":["scaffolding","vacant","vacant"],"came_from":"RB round one","client_key":"rb-lc-key-0001"}');
  l1 := (j->>'id')::uuid;
  out := out || 'a description lead keeps its source and signs, in the list''s order, once each: ' || ((select source = 'letter' and signs = array['vacant', 'scaffolding'] and came_from = 'RB round one' and contact_id is null from public.leads where id = l1)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","place":"RB again","source":"event","client_key":"rb-lc-key-0001"}');
  out := out || 'sent again with its key it is the same lead, unchanged: ' || ((j->>'id')::uuid = l1 and (j->>'already_saved')::boolean and (select source from public.leads where id = l1) = 'letter') || '; ';
  ok := true; begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","source":"gossip"}'); ok := false; exception when others then ok := sqlerrm = 'Choose where it came from'; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","signs":["moat"]}'); ok := false; exception when others then ok := ok and sqlerrm = 'Choose what tipped you off from the list'; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","signs":"vacant"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Choose what tipped you off from the list'; end;
  out := out || 'a source or a sign off the lists is refused: ' || coalesce(ok, false) || '; ';
  ok := true; begin update public.leads set signs = array['skip', 'skip'] where id = l1; ok := false; exception when check_violation then null; end;
  begin update public.leads set signs = array[null]::text[] where id = l1; ok := false; exception when check_violation then null; end;
  begin update public.leads set source = 'gossip' where id = l1; ok := false; exception when check_violation then null; end;
  out := out || 'the table refuses them too, and repeats: ' || coalesce(ok, false) || '; ';
  -- Add the owner: someone new takes the lead's source as How you met
  j := public.agent_lead_person(l1, '{"as":"main","name":"Tilly Rbtile","phone":"+64 21 000 0041","email":"Tilly.Rbtile@example.com"}'); c1 := (j->>'contact_id')::uuid;
  out := out || 'the owner added is met the way the lead came in: ' || ((select how_met = 'letter' from public.crm_contacts where id = c1)) || '; ';
  j := public.agent_lead_person(l1, '{"as":"neighbour","name":"Ned Rbnextdoor"}');
  out := out || 'someone around them is not: ' || ((select how_met is null from public.crm_contacts where id = (j->>'contact_id')::uuid)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","address":"9001 Rbtile Street, Rbvale","source":"event","name":"Tilly Rbtile","email":"tilly.rbtile@example.com"}'); l2 := (j->>'id')::uuid; pr1 := (j->>'property_id')::uuid;
  out := out || 'someone already on record keeps theirs: ' || ((select contact_id = c1 from public.leads where id = l2) and (select how_met = 'letter' from public.crm_contacts where id = c1)) || '; ';
  j := public.agent_lead_create('{"kind":"buyer","place":"RB Rbvale, 3 bedrooms","source":"open_home","name":"Bo Rbbuyer","phone":"021 000 0042"}'); l3 := (j->>'id')::uuid; c2 := (j->'person'->>'contact_id')::uuid;
  out := out || 'a new buyer takes it too: ' || ((select how_met = 'open_home' from public.crm_contacts where id = c2)) || '; ';
  -- a person made with no source stays empty; setting the lead's source later never reaches them
  j := public.agent_lead_create('{"kind":"seller","place":"RB by the creek","came_from":"RB facebook post","name":"Cass Rbcreek"}'); l4 := (j->>'id')::uuid; c3 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_save(l4, '{"source":"online","signs":["tidy","other"]}');
  out := out || 'saved later on the lead page, the person is left alone: ' || (j->>'source' = 'online' and j->'signs' = '["tidy","other"]' and j->>'came_from' = 'RB facebook post' and (select how_met is null from public.crm_contacts where id = c3)) || '; ';
  j := public.agent_lead_save(l4, '{"notes":"RB a note"}');
  out := out || 'a save that names neither keeps both: ' || (j->>'source' = 'online' and j->'signs' = '["tidy","other"]') || '; ';
  j := public.agent_lead_save(l4, '{"source":"","signs":[]}');
  out := out || 'and both can be cleared: ' || (j->>'source' is null and j->'signs' = '[]') || '; ';

  -- ── the sales report's leads, and the suggested sources ──
  insert into public.leads (kind, place, came_from) values ('buyer', 'RB report reader', 'Dunedin sales report, online') returning id into l5;
  out := out || 'a sales report lead reads as one, stored empty: ' || ((select e->>'source' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l5::text) = 'sales_report' and public.agent_lead_get(l5)->>'source' = 'sales_report' and (select source is null from public.leads where id = l5)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","place":"RB corner","came_from":"RB word of mouth"}'); l6 := (j->>'id')::uuid;
  ok := true; begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', gen_random_uuid(), 'source', 'online'))); ok := false; exception when others then ok := sqlerrm = 'Lead not found'; end;
  begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l4, 'source', 'gossip'))); ok := false; exception when others then ok := ok and sqlerrm = 'Choose where it came from'; end;
  begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l6, 'source', 'online'))); ok := false; exception when others then ok := ok and sqlerrm = 'The same lead is there twice'; end;
  begin perform public.agent_lead_sources('[]'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing to save'; end;
  out := out || 'one wrong tick saves none of them: ' || (ok and (select source is null from public.leads where id = l6)) || '; ';
  j := public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l4, 'source', 'online'), jsonb_build_object('id', l1, 'source', 'event')));
  out := out || 'the ticks save, a source already there stays: ' || (j = '{"saved":2,"kept":1}' and (select source from public.leads where id = l6) = 'referral' and (select source from public.leads where id = l4) = 'online' and (select source from public.leads where id = l1) = 'letter') || '; ';

  -- ── tags ──
  j := public.agent_person_tag(c1, '  Choir   friend ');
  tg := (j->'tag'->>'id')::uuid;
  out := out || 'a tag is made with single spaces: ' || (j->'tag'->>'name' = 'Choir friend' and (j->>'changed')::boolean) || '; ';
  j := public.agent_person_tag(c2, 'choir FRIEND', true);
  out := out || 'typed another way it is the same tag: ' || ((j->'tag'->>'id')::uuid = tg and j->'tag'->>'name' = 'Choir friend') || '; ';
  ok := true; begin insert into public.crm_tags (name) values (' CHOIR friend'); ok := false; exception when unique_violation then null; end;
  begin insert into public.crm_tags (name) values (repeat('a', 41)); ok := false; exception when check_violation then null; end;
  begin insert into public.crm_tags (name) values ('  '); ok := false; exception when check_violation then null; end;
  begin perform public.agent_person_tag(c1, repeat('a', 41)); ok := false; exception when others then ok := ok and sqlerrm = 'That is too long (40 characters at most)'; end;
  begin perform public.agent_person_tag(c1, '   '); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  begin insert into public.crm_tags (name) values (E'Choir\u00a0friend'); ok := false; exception when unique_violation then null; end;
  out := out || 'no near-duplicate, no empty and no long tag: ' || coalesce(ok, false) || '; ';
  -- any kind of space is a space, whatever this database's locale says of them: non-breaking, narrow, ideographic, a tab, a line break
  ok := true; foreach x in array array[E'Choir\u00a0friend', E'\u00a0choir\u202ffriend\u00a0', E'\u3000Choir\u2009\u00a0friend', E'Choir\tfriend', E'choir\nfriend\u2028', E'Choir\u0085FRIEND'] loop
    j := public.agent_person_tag(c2, x); ok := ok and (j->'tag'->>'id')::uuid = tg and not (j->>'changed')::boolean; end loop;
  begin perform public.agent_person_tag(c1, E'\u00a0\u2003'); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  j := public.agent_person_tag(c2, E'Rb\u00a0Brass \u2003band', true); ok := ok and j->'tag'->>'name' = 'Rb Brass band'; perform public.agent_person_tag(c2, E'RB brass\u00a0band', false);
  out := out || 'any kind of space is one space, so the tag is the same one: ' || (ok and not exists (select 1 from public.crm_contact_tags y where y.contact_id = c2 and y.tag_id = (j->'tag'->>'id')::uuid)) || '; ';
  -- what nobody can see: a character with no width, an accent typed as its own character, or both
  ok := true; foreach x in array array[E'Choir\u200b friend', E'\u200bCho\u200cir\u200d fri\u2060end', E'\ufeffchoir friend\ufeff', E'Cho\u00adir fri\u00adend', E'\u200eChoir\u200f friend', E'\u202aChoir\u202b fr\u202ciend\u202d\u202e', E'\u2066Choir \u2067fri\u2068end\u2069'] loop
    j := public.agent_person_tag(c2, x); ok := ok and (j->'tag'->>'id')::uuid = tg and not (j->>'changed')::boolean; end loop;
  j := public.agent_person_tag(c2, E'Rb Cafe\u0301 crowd'); ok := ok and (j->>'changed')::boolean and j->'tag'->>'name' = E'Rb Caf\u00e9 crowd';
  j2 := public.agent_person_tag(c2, E'RB CAF\u00c9 crowd'); ok := ok and j2->'tag'->>'id' = j->'tag'->>'id' and not (j2->>'changed')::boolean;
  j2 := public.agent_person_tag(c2, E'rb cafe\u200b\u0301 Crowd'); ok := ok and j2->'tag'->>'id' = j->'tag'->>'id';
  j2 := public.agent_person_tag(c2, 'Rb Cafe crowd'); ok := ok and j2->'tag'->>'id' <> j->'tag'->>'id';   -- without its accent it is another word
  begin insert into public.crm_tags (name) values (E'Rb Cafe\u0301 crowd'); ok := false; exception when unique_violation then null; end;
  begin insert into public.crm_tags (name) values (E'Choir\u200bfriend'); exception when unique_violation then ok := false; end;   -- no space there, so not that tag
  begin perform public.agent_person_tag(c1, E'\u200b\u2060\u00ad\u200f\u2069'); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  out := out || 'two tags that look the same are one: ' || coalesce(ok, false) || '; ';
  out := out || 'the fold can stand in an index: ' || ((select bool_and(p.provolatile = 'i') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('crm_tag_clean', 'crm_tag_fold')) and exists (select 1 from pg_index i where i.indexrelid = 'public.crm_tags_fold'::regclass and i.indisunique and i.indisvalid)) || '; ';
  perform public.agent_person_tag(c2, E'Rb Caf\u00e9 crowd', false); perform public.agent_person_tag(c2, 'Rb Cafe crowd', false);
  out := out || 'the list says how many people: ' || ((select e->>'people' from jsonb_array_elements(public.agent_tags()) e where e->>'id' = tg::text) = '2') || '; ';
  select count(*) into n from public.crm_contact_changes where contact_id = c1;
  j := public.agent_person_tag(c1, 'Choir friend'); j2 := public.agent_person_tag(c1, 'RB never had');
  perform public.agent_person_tag(c1, 'RB never had', false); perform public.agent_person_tag(c1, 'RB never had', false); perform public.agent_person_tag(c1, 'RB no such tag', false);
  out := out || 'each real change kept once, repeats not: ' || (not (j->>'changed')::boolean and (select count(*) from public.crm_contact_changes where contact_id = c1) = n + 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c1 and what = 'tag_add' and target = tg;
  out := out || 'adding a tag can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, it is off them and still on the other: ' || (not exists (select 1 from public.crm_contact_tags where contact_id = c1 and tag_id = tg) and exists (select 1 from public.crm_contact_tags where contact_id = c2 and tag_id = tg)) || '; ';
  perform public.agent_person_tag(c1, 'Choir friend'); perform public.agent_person_tag(c1, 'choir friend', false);
  select id into ch from public.crm_contact_changes where contact_id = c1 and what = 'tag_remove' and target = tg order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'taking one off can be undone: ' || (exists (select 1 from public.crm_contact_tags where contact_id = c1 and tag_id = tg)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then null; end;
  out := out || 'and only once: ' || coalesce(ok, false) || '; ';

  -- ── interested in ──
  insert into public.properties (address) values ('9002 Rbtile Street, Rbvale') returning id into pf;
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-12-09', 'property_id', pf)); lk := (j->>'id')::uuid;
  out := out || 'an enquiry on a property file: ' || ((select role = 'enquirer' and started_on = '2026-12-09' and is_current and source = 'tim' from public.crm_property_links where id = lk)) || '; ';
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-14', 'property_id', pf)); lk2 := (j->>'id')::uuid;
  out := out || 'the open home beside it, newest first: ' || (jsonb_array_length(j->'interests') = 2 and j->'interests'->0->>'how' = 'open_home' and j->'interests'->0->>'on' = '2026-12-14') || '; ';
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-01', 'property_id', pf));
  out := out || 'an earlier date again changes nothing: ' || ((select started_on = '2026-12-14' from public.crm_property_links where id = lk2) and (select count(*) from public.crm_contact_changes where contact_id = c2 and target = lk2) = 1) || '; ';
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pf));
  out := out || 'the later date wins, one row: ' || ((select started_on = '2026-12-20' from public.crm_property_links where id = lk2) and (select count(*) from public.crm_property_links where contact_id = c2 and property_id = pf) = 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_add' and target = lk2 order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, the earlier date is back: ' || ((select started_on = '2026-12-14' from public.crm_property_links where id = lk2)) || '; ';
  -- a typed address: the same one is that record; another way of writing it is refused; a new one is a profile only
  j := public.agent_person_interest(c1, '{"how":"viewing","on":"2026-12-10","address":"9002  rbtile Street, Rbvale"}');
  out := out || 'the same address typed is the same record: ' || ((j->>'property_id')::uuid = pf) || '; ';
  ok := true; begin perform public.agent_person_interest(c1, '{"how":"enquired","address":"9002 Rbtile St, Rbvale"}'); ok := false; exception when others then get stacked diagnostics x = pg_exception_detail; ok := sqlerrm like 'That address looks like one on record as "%Choose it, or say it is a different property' and x = 'property:' || pf; end;
  out := out || 'written another way, asked about first, with which one: ' || coalesce(ok, false) || '; ';
  j := public.agent_person_interest(c1, '{"how":"enquired","address":"9003 Rbtile Street, Rbvale"}'); pr2 := (j->>'property_id')::uuid;
  out := out || 'a new place is a profile only, today by default: ' || ((select profile_only from public.properties where id = pr2) and (j->>'on')::date = today) || '; ';
  insert into public.for_sale_homes (address, suburb) values ('9004 Rbtile Street, Rbvale', 'Rbvale') returning id into hs;
  j := public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'for_sale_id', hs));
  out := out || 'a home for sale finds or makes its place, the suburb once: ' || ((select address = '9004 Rbtile Street, Rbvale' and profile_only from public.properties where id = (j->>'property_id')::uuid)) || '; ';
  j2 := public.agent_person_interest(c2, jsonb_build_object('how', 'viewing', 'for_sale_id', hs));
  out := out || 'and the next person has the same place: ' || (j2->>'property_id' = j->>'property_id') || '; ';
  ok := true; begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'on', (today + 1)::text, 'property_id', pf)); ok := false; exception when others then ok := sqlerrm = 'That date has not come yet'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'bought', 'property_id', pf)); ok := false; exception when others then ok := ok and sqlerrm = 'Choose how they were interested'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'on', '2026-02-31', 'property_id', pf)); ok := false; exception when others then ok := ok and sqlerrm = 'Check the date'; end;
  begin perform public.agent_person_interest(c1, '{"how":"viewing","address":"  "}'); ok := false; exception when others then ok := ok and sqlerrm = 'Add the address'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'property_id', gen_random_uuid())); ok := false; exception when others then ok := ok and sqlerrm = 'Property not found'; end;
  begin   -- a place "Use that record" has just emptied; the inner raise puts its address back
    update public.properties set address = '' where id = (j->>'property_id')::uuid;
    begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'enquired', 'property_id', j->>'property_id')); ok := false; exception when others then ok := ok and sqlerrm = 'That home has no address on record now. Choose it again'; end;
    raise exception 'put back';
  exception when others then ok := ok and sqlerrm = 'put back'; end;
  out := out || 'a day to come, a made up how, a bad date, no address, no home: refused: ' || coalesce(ok, false) || '; ';
  -- interest never reads as owning, never puts them on a file, never makes a lead or a timeline
  j := public.agent_person_get(c2);
  out := out || 'interest never reads as owning: ' || (jsonb_array_length(j->'owns') = 0 and jsonb_array_length(j->'interests') = 3) || '; ';
  out := out || 'the page says nothing of the home''s file: ' || (jsonb_array_length(j->'on_files') = 0 and not exists (select 1 from public.property_people where property_id = pf)) || '; ';
  out := out || 'no lead and no file is made from it: ' || (not exists (select 1 from public.leads where property_id in (pf, pr2)) and (select count(*) from public.properties where not profile_only) = props_n + 1) || '; ';
  select count(*) into tl_before from public.property_timelines where property_id = pr2;
  out := out || 'no timeline starts for the new place: ' || (tl_before = 0) || '; ';
  out := out || 'and the lead at another place lists no new owner: ' || (jsonb_array_length(public.agent_lead_get(l2)->'owners') = 0) || '; ';
  -- remove, and its undo
  j := public.agent_person_interest(c2, jsonb_build_object('remove', true, 'id', lk));
  out := out || 'removed: ' || (not exists (select 1 from public.crm_property_links where id = lk) and jsonb_array_length(j->'interests') = 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_remove' and target = lk;
  perform public.agent_person_change_undo(ch);
  out := out || 'and undone, back as it was: ' || ((select role = 'enquirer' and started_on = '2026-12-09' and property_id = pf from public.crm_property_links where id = lk)) || '; ';
  select id into lk2 from public.crm_property_links where contact_id = c1 and property_id = pr1 and role = 'owner';
  ok := lk2 is not null; begin perform public.agent_person_interest(c1, jsonb_build_object('remove', true, 'id', lk2)); ok := false; exception when others then ok := ok and sqlerrm = 'Not found'; end;
  out := out || 'an owning can''t be removed as an interest: ' || (ok and exists (select 1 from public.crm_property_links where id = lk2)) || '; ';
  -- a file in Removed: not chosen, not listed, back when it is
  insert into public.record_shelf (kind, record_id, state, label) values ('property', pf, 'removed', '9002 Rbtile Street');
  ok := true; begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'enquired', 'property_id', pf)); ok := false; exception when others then ok := sqlerrm = 'That address is a property file in Removed'; end;
  begin perform public.agent_person_interest(c1, '{"how":"enquired","address":"9002 Rbtile St, Rbvale"}'); ok := false; exception when others then ok := ok and sqlerrm = 'That address is a property file in Removed'; end;
  out := out || 'a file in Removed is refused and not listed: ' || (ok and not exists (select 1 from jsonb_array_elements(public.agent_person_get(c2)->'interests') i where i->>'property_id' = pf::text)) || '; ';
  delete from public.record_shelf where kind = 'property' and record_id = pf;
  out := out || 'brought back, it is listed again: ' || (exists (select 1 from jsonb_array_elements(public.agent_person_get(c2)->'interests') i where i->>'property_id' = pf::text)) || '; ';

  -- ── archive: an interest on a property file doesn't hold them ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ida Rbinterest', 'lead', 'unknown', 'contact') returning id into c4;
  perform public.agent_person_interest(c4, jsonb_build_object('how', 'enquired', 'property_id', pf));
  j := public.agent_person_archive(c4);
  out := out || 'someone only interested in a file''s home can be archived: ' || (j->>'archived_at' is not null) || '; ';
  update public.crm_contacts set archived_at = null, archived_by = null, status = 'active' where id = c4;
  insert into public.crm_property_links (contact_id, property_id, role, source) values (c4, pf, 'owner', 'tim');
  ok := true; begin perform public.agent_person_archive(c4); ok := false; exception when others then ok := sqlerrm = 'They are on a property file, so they stay'; end;
  out := out || 'an owner still can''t: ' || coalesce(ok, false) || '; ';

  -- ── their picture ──
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source, title) values (c2, 'Photo', 'rb-face.jpg', 'people/' || c2 || '/photos/rb-face.jpg', 'people/' || c2 || '/photos/rb-face-t.jpg', 'property-files', 'image/jpeg', 'uploaded', 'RB at the open home') returning id into doc;
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c1, 'Photo', 'rb-other.jpg', 'people/' || c1 || '/photos/rb-other.jpg', 'people/' || c1 || '/photos/rb-other-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc2;
  j := public.agent_person_card(c2, doc);
  out := out || 'a photo filed with them is their picture: ' || ((select card_doc_id = doc from public.crm_contacts where id = c2) and public.agent_person_get(c2)->>'card_doc_id' = doc::text and (select e->>'person_card_doc_id' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l3::text) = doc::text) || '; ';
  ok := true; begin perform public.agent_person_card(c2, doc2); ok := false; exception when others then ok := sqlerrm = 'That picture is not filed with them'; end;
  out := out || 'someone else''s photo is refused: ' || coalesce(ok, false) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'picture';
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, no picture: ' || ((select card_doc_id is null from public.crm_contacts where id = c2)) || '; ';
  perform public.agent_person_card(c2, doc); perform public.agent_person_card(c2, doc);
  out := out || 'picked again, kept once: ' || ((select count(*) from public.crm_contact_changes where contact_id = c2 and what = 'picture' and undo_of is null) = 2) || '; ';
  update public.property_documents set archived_at = now(), archived_by = 'rb' where id = doc;
  out := out || 'archived, it stops showing: ' || (public.agent_person_get(c2)->>'card_doc_id' is null) || '; ';
  update public.property_documents set archived_at = null, archived_by = null where id = doc;

  -- ── what the tiles read ──
  insert into public.crm_tasks (title, due_at, contact_id) values ('RB ring them', now() - interval '3 days', c2);
  perform public.agent_lead_step(l3, jsonb_build_object('title', 'RB call back', 'due_on', (today + 3)::text));
  perform public.agent_lead_touch(l3, '{"channel":"call","summary":"RB rang"}');
  select e into j from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l3::text;
  out := out || 'a tile''s tasks and overdue: ' || (j->>'tasks_open' = '2' and j->>'tasks_overdue' = '1' and jsonb_array_length(j->'task_ids') = 2) || '; ';
  out := out || 'its last touch: ' || ((j->>'last_touch')::timestamptz > now() - interval '1 day') || '; ';
  out := out || 'its tags and interests: ' || (j->'tags'->0->>'name' = 'Choir friend' and jsonb_array_length(j->'interests') = 3 and j->'interests'->0->>'contact_id' = c2::text) || '; ';
  select e into j from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l1::text;
  out := out || 'search finds the name, the place, the note, the email and the number however it was typed: ' || (j->>'find' like '%tilly rbtile%' and j->>'find' like '%over the road from the hall%' and j->>'find' like '%rb round one%'
    and j->>'find' like '%tilly.rbtile@example.com%' and j->>'find' like '%64210000041%' and j->>'find' like '%0210000041%' and j->>'find' = lower(j->>'find')) || '; ';
  out := out || 'a goal with nobody on it still reads: ' || ((select e->>'find' like '%rb corner%' and e->'tags' = '[]' and e->>'last_touch' is null from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l6::text)) || '; ';
  out := out || 'agent_leads keeps what it had: ' || ((select e ? 'step' and e ? 'people' and e ? 'doubts' and e ? 'card_doc_id' and e ? 'came_from' and e ? 'relationship' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l1::text)) || '; ';
  j := public.agent_people_cards();
  select e into j2 from jsonb_array_elements(j) e where e->>'id' = c1::text;
  out := out || 'people as tiles, leads included, once each: ' || ((select count(*) from jsonb_array_elements(j) e where e->>'id' in (c1::text, c2::text, c3::text)) = 3 and j2->>'relationship' = 'lead' and j2->>'how_met' = 'letter') || '; ';
  out := out || 'their homes are what they own, never what interested them: ' || (jsonb_array_length(j2->'homes') = (select count(*) from public.crm_property_links z where z.contact_id = c1 and z.role = 'owner' and z.property_id = pr1) and not exists (select 1 from jsonb_array_elements(j2->'homes') h where h->>'property_id' = pf::text)) || '; ';
  out := out || 'with their goals: ' || (jsonb_array_length(j2->'leads') = 2) || '; ';
  out := out || 'nobody archived: ' || (not exists (select 1 from jsonb_array_elements(j) e join public.crm_contacts c on c.id::text = e->>'id' where c.archived_at is not null)) || '; ';

  -- ── "Use that record": the interest goes with the place ──
  j := public.agent_lead_create('{"kind":"seller","place":"RB brick place","address":"9008 Rbtile Street, Rbvale","name":"Una Rbuse"}'); l7 := (j->>'id')::uuid; old_ := (j->>'property_id')::uuid;
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-12-02', 'property_id', old_));
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-11-02', 'address', '9009 Rbtile Street, Rbvale')); select property_id into pl from public.crm_property_links where contact_id = c2 and role = 'enquirer' and started_on = '2026-11-02';
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'viewing', 'on', '2026-12-03', 'property_id', old_)); lk := (j->>'id')::uuid; perform public.agent_person_interest(c2, jsonb_build_object('remove', true, 'id', lk));
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_remove' and target = lk; ok := public.contact_change_can_undo(ch);
  perform public.agent_lead_use_record(l7, pl, '9009 Rbtile Street, Rbvale');
  out := out || 'the interest moves to the record used, the later date kept: ' || ((select started_on = '2026-12-02' and is_current from public.crm_property_links where contact_id = c2 and property_id = pl and role = 'enquirer') and not exists (select 1 from jsonb_array_elements(public.person_interests_json(c2)) i where i->>'property_id' = old_::text)) || '; ';
  out := out || 'and the old place lets go of its address: ' || ((select address = '' from public.properties where id = old_)) || '; ';
  ok := ok and not public.contact_change_can_undo(ch); begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'That home has no address on record now. Add it again under Interested in'; end;
  out := out || 'an interest removed there before is not offered back, or put back, on a place with no address: ' || (coalesce(ok, false) and not exists (select 1 from public.crm_property_links where id = lk)) || '; ';

  -- ── "Same person": tags, interest and picture come across ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Kit Rbkept', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'phone', '021 000 0077', null, 'given', null, null);
  perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pf));
  j := public.agent_lead_create('{"kind":"seller","place":"RB kit again","source":"phone","name":"Kit Rbkept","phone":"021 000 0077"}'); c6 := (j->'person'->>'contact_id')::uuid;
  if c6 = c5 or j->'person'->>'doubt' is null then out := out || 'THE DOUBT WAS NOT MADE; '; else
    perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pf)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pf));
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-kit.jpg', 'people/' || c6 || '/photos/rb-kit.jpg', 'people/' || c6 || '/photos/rb-kit-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc3;
    perform public.agent_person_card(c6, doc3);
    select id into lk from public.person_links where contact_id = c6 and doubt is not null limit 1;
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'joined: tag, interests with the later date, and picture on the one kept: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and exists (select 1 from jsonb_array_elements(public.person_tags_json(c5)) t where t->>'name' = 'RB club')
      and (select started_on = '2026-12-18' and is_current from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'enquirer') and (select is_current from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'viewing')
      and public.person_card_doc(c5) = doc3 and (select how_met is null from public.crm_contacts where id = c5)) || '; ';
  end if;

  -- the same, whatever raised the question: here a name on a property file. Both have a tag of their own and one the same; the later date is
  -- once the duplicate's, once the kept person's; one interest only the duplicate has; the kept person's own had been ended. Neither photo
  -- moves on this path, so the kept person, with no picture picked, still has none, and the duplicate's stays with the archived record
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent, relationship) values ('person', 'Moa Rbkeep', 'Moa Rbkeep', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'email', 'rb-lc-moa@example.com', null, 'given', null, null);
  insert into public.property_people (property_id, legal_name, email) values (pf, 'Nia Rbdouble', 'rb-lc-moa@example.com') returning id, contact_id into pp, c6;
  select id into lk from public.person_links where source = 'property_people' and source_id = pp and contact_id = c6 and doubt is not null and doubt_contact_id = c5;
  if lk is null or c6 = c5 then out := out || 'THE FILE DOUBT WAS NOT MADE; '; else
    perform public.agent_person_tag(c5, 'RB club'); perform public.agent_person_tag(c5, 'RB keeper'); perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_tag(c6, 'RB double');
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pr2));
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'open_home', 'on', '2026-12-05', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-08', 'property_id', pl)); insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pl, 'viewing', false, '2026-12-22', '2026-12-23', 'tim');
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-nia.jpg', 'people/' || c6 || '/photos/rb-nia.jpg', 'people/' || c6 || '/photos/rb-nia-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_card(c6, doc4);
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'joined from a property file: both people''s tags, each once: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB club, RB double, RB keeper' from jsonb_array_elements(public.person_tags_json(c5)) t)) || '; ';
    out := out || 'both people''s interests, the later date whichever had it, none ended: ' || ((select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
        = 'enquirer 2026-12-18 true -, open_home_attendee 2026-12-20 true -, viewing 2026-12-19 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr2)
      and (select is_current and ended_on is null and started_on = '2026-12-08' from public.crm_property_links where contact_id = c5 and property_id = pl and role = 'viewing')
      and not exists (select 1 from public.crm_property_links d where d.contact_id = c6 and d.role in ('enquirer', 'open_home_attendee', 'viewing') and not exists (select 1 from public.crm_property_links k where k.contact_id = c5 and k.property_id = d.property_id and k.role = d.role and k.is_current and k.started_on >= d.started_on))) || '; ';
    out := out || 'they are the owner on the file now, and the list on the page reads one of each: ' || ((select contact_id = c5 from public.property_people where id = pp) and exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'owner' and is_current)
      and jsonb_array_length(public.agent_person_get(c5)->'interests') = 4) || '; ';
    out := out || 'their photos stay where they were, so no picture comes across: ' || ((select contact_id = c6 from public.property_documents where id = doc4) and (select card_doc_id is null from public.crm_contacts where id = c5) and public.person_card_doc(c5) is null) || '; ';
  end if;
  -- and a lawyer's link, on two files: the first answer leaves the duplicate on the other file, so nothing moves yet; the second carries. The kept
  -- person has a picture of their own picked, which stays theirs
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent, relationship) values ('person', 'Lana Rblaw', 'Lana Rblaw', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'email', 'rb-lc-law@example.com', null, 'given', null, null);
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c5, 'Photo', 'rb-lana.jpg', 'people/' || c5 || '/photos/rb-lana.jpg', 'people/' || c5 || '/photos/rb-lana-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc5;
  perform public.agent_person_card(c5, doc5);
  insert into public.agreements (property_id) values (pf) returning id into ag;
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email) values (ag, 'Otto Rbpartner', 'Rbfirm Law', 'rb-lc-law@example.com') returning id into ll;
  select id, contact_id into lk, c6 from public.person_links where source = 'lawyer_link' and source_id = ll and doubt is not null and doubt_contact_id = c5;
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email) values (ag, 'Otto Rbpartner', 'Rbfirm Law', 'rb-lc-law@example.com') returning id into ll;
  select id into lk2 from public.person_links where source = 'lawyer_link' and source_id = ll and contact_id = c6;
  if lk is null or lk2 is null or c6 = c5 then out := out || 'THE LAWYER DOUBT WAS NOT MADE; '; else
    update public.person_links set doubt = 'RB check', doubt_contact_id = c5 where id = lk2 and doubt is null;
    perform public.agent_person_tag(c6, 'RB lawyers'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-11', 'property_id', pr2));
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-otto.jpg', 'people/' || c6 || '/photos/rb-otto.jpg', 'people/' || c6 || '/photos/rb-otto-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_card(c6, doc4);
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'a lawyer still on another link keeps their own record as it is: ' || ((select archived_at is null from public.crm_contacts where id = c6) and jsonb_array_length(public.person_tags_json(c6)) = 1 and jsonb_array_length(public.person_interests_json(c6)) = 1 and public.person_card_doc(c6) = doc4) || '; ';
    perform public.agent_person_link_resolve(lk2, true);
    out := out || 'joined from a lawyer''s link: the tag and the interest come across: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and exists (select 1 from jsonb_array_elements(public.person_tags_json(c5)) t where t->>'name' = 'RB lawyers')
      and (select is_current and started_on = '2026-12-11' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'enquirer') and exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'solicitor' and is_current)) || '; ';
    out := out || 'and the kept person''s own picture stays: ' || ((select card_doc_id = doc5 from public.crm_contacts where id = c5) and public.person_card_doc(c5) = doc5) || '; ';
  end if;

  -- ── with 083: a no and everything else come across in one join, whatever raised the question ──
  -- (the rows the questions are about are made up; a photo moves only with a goal, and lead_person_join finds no goal behind a made up lead_person)
  ok := true; y := '';
  foreach src in array array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person'] loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rbkept ' || src, 'other', 'opted_in', 'RB asked for them') returning id into c5;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rbnew ' || src, 'other', 'opted_out', 'RB told you no') returning id into c6;
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-new.jpg', 'people/' || c6 || '/photos/rb-new.jpg', 'people/' || c6 || '/photos/rb-new-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_tag(c6, 'RB both'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-18', 'property_id', pr2)); perform public.agent_person_card(c6, doc4);
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, src, gen_random_uuid(), 'new', 'RB check', c5) returning id into lk;
    j := public.agent_person_link_resolve(lk, true);
    if not coalesce(j->'said' = '{"emails_no":true}'::jsonb and (select marketing_consent = 'opted_out' and consent_source = 'RB told you no' from public.crm_contacts where id = c5) and (select archived_at is not null from public.crm_contacts where id = c6)
      and (select count(*) = 1 from public.crm_contact_tags where contact_id = c5) and (select is_current and started_on = '2026-12-18' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'viewing')
      and (public.person_card_doc(c5) is not distinct from case when src = 'lead' then doc4 end) and jsonb_array_length(public.person_interests_json(c6)) = 0, false) then ok := false; y := y || src || ' '; end if;
  end loop;
  out := out || 'nine kinds of question, one join each: the no, the tag, the interest, and from a goal the picture: ' || ok || coalesce(nullif(' (' || y || ')', ' ()'), '') || '; ';
  -- a chain: the third record's question names the second, the second's the first. Joined one after the other, both people's tags and the no land on the first
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain one', 'other', 'opted_in') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain two', 'other', 'unknown') returning id into c6;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain three', 'other', 'opted_out') returning id into c7;
  perform public.agent_person_tag(c6, 'RB second'); perform public.agent_person_tag(c7, 'RB third'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-03', 'property_id', pr2)); perform public.agent_person_interest(c7, jsonb_build_object('how', 'enquired', 'on', '2026-12-13', 'property_id', pr2));
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c7, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c6) returning id into lk2;
  perform public.agent_person_link_resolve(lk, true); j := public.agent_person_link_resolve(lk2, true);
  out := out || 'a chain: everything lands on the one kept: ' || (coalesce((j->>'contact_id')::uuid = c5 and (j->'said'->>'emails_no')::boolean, false) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB second, RB third' from jsonb_array_elements(public.person_tags_json(c5)) t)
    and (select started_on = '2026-12-13' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'enquirer') and (select count(*) = 2 from public.crm_contacts where id in (c6, c7) and archived_at is not null)) || '; ';
  -- the newer record stays, as something else still names it: the no comes across now, the rest when the last question is answered
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbstay one', 'other', 'opted_in') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbstay two', 'other', 'opted_out') returning id into c6;
  perform public.agent_person_tag(c6, 'RB stays'); insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk2;
  j := public.agent_person_link_resolve(lk, true); ok := (j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' from public.crm_contacts where id = c5) and (select archived_at is null from public.crm_contacts where id = c6) and jsonb_array_length(public.person_tags_json(c5)) = 0 and jsonb_array_length(public.person_tags_json(c6)) = 1;
  j := public.agent_person_link_resolve(lk2, true);
  out := out || 'the newer one stays for now: the no at once, the tag with the last answer: ' || coalesce(ok and not (j ? 'said') and jsonb_array_length(public.person_tags_json(c5)) = 1 and (select archived_at is not null from public.crm_contacts where id = c6), false) || '; ';

  -- ── the check for doubles (097): the second road to a join carries the same things ──
  -- two people with one number. First nobody has asked about them, so no question is answered on the way; then one of them is on a property file, so one is
  foreach src in array array['nobody asked', 'on a file'] loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dee Rbtwice', 'other', 'unknown') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dee Rbtwice again', 'other', 'unknown') returning id into c6;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c5, 'mobile', case src when 'on a file' then '021 000 0092' else '021 000 0091' end, 'tim'), (c6, 'mobile', case src when 'on a file' then '021 000 0092' else '021 000 0091' end, 'tim');
    if src = 'on a file' then insert into public.property_people (property_id, legal_name, contact_id) values (pf, 'Dee Rbtwice again', c6) returning id into pp; insert into public.person_links (contact_id, source, source_id, matched_by, property_id) values (c6, 'property_people', pp, 'tim', pf) on conflict (source, source_id) do update set contact_id = excluded.contact_id, doubt = null, doubt_contact_id = null; end if;
    perform public.agent_person_tag(c5, 'RB club'); perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_tag(c6, 'RB twice');
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pr2));
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'open_home', 'on', '2026-12-05', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-08', 'property_id', pl)); insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pl, 'viewing', false, '2026-12-22', '2026-12-23', 'tim');
    insert into public.crm_property_links (contact_id, property_id, role, started_on, source) values (c5, pl, 'owner', '2026-06-02', 'tim'), (c6, pl, 'owner', '2026-06-01', 'tim');
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-dee.jpg', 'people/' || c6 || '/photos/rb-dee.jpg', 'people/' || c6 || '/photos/rb-dee-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4; perform public.agent_person_card(c6, doc4);
    j2 := public.agent_double_get('person', c5, c6);
    perform public.agent_person_tag(c6, 'RB just now'); j := public.agent_person_double_join(c5, c6, j2->>'seen');
    out := out || 'doubles, ' || src || ': a tag added since he looked is seen, and nothing is joined: ' || coalesce(j->>'state' = 'changed' and (select archived_at is null from public.crm_contacts where id = c6), false) || '; ';
    j := public.agent_person_double_join(c5, c6, public.agent_double_get('person', c5, c6)->>'seen');
    out := out || 'doubles, ' || src || ': joined with every tag: ' || coalesce(j->>'state' = 'joined' and (select archived_at is not null from public.crm_contacts where id = c6) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB club, RB just now, RB twice' from jsonb_array_elements(public.person_tags_json(c5)) t), false) || '; ';
    out := out || 'doubles, ' || src || ': the later date whichever had it, none ended, none left behind, and owning as 097 has it: ' || coalesce((select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
        = 'enquirer 2026-12-18 true -, open_home_attendee 2026-12-20 true -, viewing 2026-12-19 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr2)
      and (select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role) = 'owner 2026-06-01 true -, viewing 2026-12-08 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pl)
      and jsonb_array_length(public.person_interests_json(c5)) = 4 and jsonb_array_length(public.person_interests_json(c6)) = 0, false) || '; ';
    out := out || 'doubles, ' || src || ': the picture picked for the other one comes with its photo: ' || coalesce(public.person_card_doc(c5) = doc4, false) || '; ';
  end loop;
  -- two files for one home: someone interested in both, the same how
  insert into public.properties (address) values ('9021 Rbtile Street, Rbvale') returning id into pr1; insert into public.properties (address) values ('9021 Rbtile St, Rbvale') returning id into old_;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pr1, 'enquirer', true, '2026-12-01', null, 'tim'), (c5, old_, 'enquirer', true, '2026-12-15', null, 'tim'), (c5, pr1, 'viewing', true, '2026-12-20', null, 'tim'), (c5, old_, 'viewing', true, '2026-12-02', null, 'tim'),
    (c5, pr1, 'open_home_attendee', false, '2026-11-01', '2026-11-02', 'tim'), (c5, old_, 'open_home_attendee', true, '2026-10-01', null, 'tim'), (c1, old_, 'enquirer', true, '2026-12-05', null, 'tim'), (c1, pr1, 'owner', false, '2020-01-01', '2024-01-01', 'tim'), (c1, old_, 'owner', true, '2021-01-01', null, 'tim');
  j := public.agent_home_double_join(pr1, old_, public.agent_double_get('home', pr1, old_)->>'seen');
  out := out || 'doubles, two files for one home: each interest once, the later date, someone only on the other one too, and an owner that had ended stays ended: ' || coalesce(j->>'state' = 'joined' and (select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
      = 'enquirer 2026-12-15 true -, open_home_attendee 2026-10-01 true -, viewing 2026-12-20 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr1)
    and (select string_agg(x0.role || ' ' || x0.is_current, ', ' order by x0.role) = 'enquirer true, owner false' from public.crm_property_links x0 where x0.contact_id = c1 and x0.property_id = pr1) and not exists (select 1 from public.crm_property_links where property_id = old_ and is_current), false) || '; ';
  -- two goals: the source it had none of, what tipped him off on either, once each; where both say how, the kept one's stays and the other is in the notes
  insert into public.leads (kind, place, contact_id, property_id, signs) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, array['garden', 'vacant']) returning id into l1; insert into public.leads (kind, place, contact_id, property_id, source, signs) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, 'letter', array['skip', 'vacant']) returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the source and the signs come across, in the list''s order: ' || coalesce(j->>'state' = 'joined' and (select source = 'letter' and signs = array['vacant', 'skip', 'garden'] and notes = '' from public.leads where id = l1) and (select source = 'letter' and signs = array['skip', 'vacant'] and closed_reason = 'joined' from public.leads where id = l2), false) || '; ';
  insert into public.leads (kind, place, contact_id, property_id, source) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, 'referral') returning id into l2; j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: two sources, the kept one''s stays and the other goes in the notes: ' || coalesce(j->>'state' = 'joined' and (select source = 'letter' and notes like 'From the goal joined on %, source: Referral.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB reader', c5, 'Dunedin sales report, online') returning id into l1; insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB reader', c5, 'open_home') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: a sales report lead goes on reading as one: ' || coalesce(j->>'state' = 'joined' and public.agent_lead_get(l1)->>'source' = 'sales_report' and (select source is null and notes like '%source: Open home.' from public.leads where id = l1), false) || '; ';
  -- a goal that is the sales report's by its words alone, no source set. The kept one has no words: they come across and say so by themselves, so nothing is
  -- set. It has words of its own: the source is set, or it would stop reading as one. It has a source: that stays, and the other is in the notes
  insert into public.leads (kind, place, contact_id) values ('buyer', 'RB words one', c5) returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words one', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the sales report''s words come across and nothing is set for him: ' || coalesce(j->>'state' = 'joined' and public.agent_lead_get(l1)->>'source' = 'sales_report' and (select source is null and came_from = 'Dunedin sales report, Rbvale' and notes = '' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words two', c5, 'Rang from a flyer') returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words two', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: where the kept one has its own words it still reads as the sales report: ' || coalesce(j->>'state' = 'joined' and (select source = 'sales_report' and came_from = 'Rang from a flyer' and notes like 'From the goal joined on %, came from Dunedin sales report, Rbvale.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB words three', c5, 'referral') returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words three', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: a source known by its words is in the notes too, and the kept one stays: ' || coalesce(j->>'state' = 'joined' and (select source = 'referral' and notes like 'From the goal joined on %, source: Sales report.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words four', c5, 'Dunedin sales report, Rbvale') returning id into l1; insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB words four', c5, 'sales_report') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the sales report by words and by source is one source, nothing noted: ' || coalesce(j->>'state' = 'joined' and (select source is null and notes = '' from public.leads where id = l1), false) || '; ';
  -- an interest and an owner taken off a home that is then joined into another: neither is put back on the one that went (caught in the act: leads-cards-race.js)
  insert into public.properties (address) values ('9022 Rbtile Street, Rbvale') returning id into pr1; insert into public.properties (address) values ('9022 Rbtile St, Rbvale') returning id into old_;
  j2 := public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'property_id', old_)); perform public.agent_person_interest(c5, jsonb_build_object('remove', true, 'id', j2->>'id'));
  perform public.agent_contact_owns(c5, '{"address":"9022 Rbtile St, Rbvale"}');
  select x0.id into lk from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = old_ and x0.role = 'owner'; perform public.agent_contact_owns(c5, jsonb_build_object('remove', true, 'id', lk));
  j := public.agent_home_double_join(pr1, old_, public.agent_double_get('home', pr1, old_)->>'seen'); ok := j->>'state' = 'joined';
  foreach x in array array['interest_remove', 'owns_remove'] loop select id into ch from public.crm_contact_changes where contact_id = c5 and what = x and before->>'property_id' = old_::text;
    begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'That address is a property file in Removed'; end; end loop;
  out := out || 'an interest and an owner are not put back on a home joined into another: ' || coalesce(ok and not exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = old_), false) || '; ';
  -- every pointer at a person, a home or a goal that is here now (098's and the directory's tables too, where they are on) is on 097's list, so no join
  -- is refused for one of ours; and nothing of ours points at one without a key
  out := out || 'the check for doubles knows every pointer there is: ' || coalesce((select string_agg(v.k || ' ' || r.relname || '.' || a.attname, ', ') from (values ('person', 'public.crm_contacts'::regclass), ('home', 'public.properties'), ('goal', 'public.leads')) v(k, t)
      join pg_constraint fk on fk.contype = 'f' and fk.confrelid = v.t join pg_class r on r.oid = fk.conrelid join pg_attribute a on a.attrelid = r.oid and a.attnum = any (fk.conkey)
     where r.relnamespace = 'public'::regnamespace and not exists (select 1 from public.double_known(v.k) n where n.col = r.relname || '.' || a.attname)) || ' ARE NOT ON IT', 'true') || '; ';

  -- ── How you met: the wider list on the person page ──
  perform public.agent_contact_save(c3, '{"how_met":{"how":"community_group","note":"RB hall"}}');
  out := out || 'How you met takes the new ones, in words: ' || ((select how_met = 'community_group' from public.crm_contacts where id = c3) and (select label like 'How you met: Not noted to Community group%' from public.crm_contact_changes where contact_id = c3 and what = 'how_met')) || '; ';

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  ok := true;
  foreach x in array array['select public.agent_leads()', 'select public.agent_people_cards()', 'select public.agent_tags()', format('select public.agent_person_tag(%L, ''x'')', c1), format('select public.agent_person_interest(%L, ''{}'')', c1),
      format('select public.agent_person_card(%L, null)', c1), 'select public.agent_lead_sources(''[]'')', format('select public.agent_person_get(%L)', c1), format('select public.agent_lead_get(%L)', l1)] loop
    begin execute x; ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  end loop;
  out := out || 'nobody else may read or change any of it: ' || coalesce(ok, false) || '; ';
  perform set_config('request.jwt.claims', '', true);

  -- ── signed records ──
  out := out || 'no signature changed: ' || ((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before) || '; ';
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  if out is null then raise exception 'ROLLBACK PROBLEMS: a check came back empty'; end if;
  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
