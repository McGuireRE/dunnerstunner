-- 099: Leads and People as picture tiles (onboarding/PIPELINE-PLAN.md, part A1): sources, signs, tags, interest, a person's picture.
-- Tim, 22 December 2026: 7:24am "Yes to all. Storyboard nailed it"; 10:09am "9 yes 10 yes 11 yes 12 yes 13 ok 14 ok"; the go-ahead to
-- build, 25 December 2026, 7:45am. Written and tested on the local stand-in only (tests/leads-cards-rollback.js); NOT applied.
--
-- ORDER: the last of its line. 085, 086, 089, 091, 092, 083 ("Same person" never loses a no), 095, 096 and 097 (the check for doubles) are live
-- (25 December 2026); 082 (photos), 098 (Your campaign) and 081_directory (Lawyers and Agents) go on before it, then 099.
-- agent_person_link_resolve below is 083's text, and the three joins of section 7b are 097's, each with lines marked 099 added, so this stops by
-- itself if either is not there, or if one of those four functions has changed since. None of those jobs replaces another function named here:
-- 082's part in a join of two homes is in guard_property_document, and 098 replaces 097's double_side and double_plan, which this leaves alone.
-- 082, 098 and 081_directory it neither needs nor touches: the page reads a home's photo order itself. No table of theirs or of this one adds a
-- pointer at a person, home or goal that 097's double_known doesn't know (looked for in the catalogue by tests/leads-cards-rollback.sql).
--
-- Additive. Nothing is dropped and no stored row changes:
--   crm_sources()           new: the one source list. leads.source and crm_contacts.how_met both check against it. how_met's check widens
--                           (spotted, community_group, relationship are new); "letter" keeps its key and now reads "Golden Letters", so
--                           the migration refuses to run if any person already has it (none did on live, 24 December 2026).
--   leads                   source (null, or in the list) and signs (what tipped Tim off: checked list, no repeats).
--   crm_tags                a unique index on the folded name, and a length check (both tag tables were empty).
--   crm_property_links      one more role, viewing (a private viewing). enquirer and open_home_attendee were there already.
--   crm_contacts            card_doc_id: the picture Tim picked for them.
--   crm_contact_changes     what gains tag_add, tag_remove, interest_add, interest_remove, picture.
--   agent_lead_sources, agent_tags, agent_person_tag, agent_person_interest, agent_person_card, agent_people_cards: new, Tim's (security
--                           definer, is_agent first, closed to PUBLIC and anon). Nothing here sends anything, and no function a vendor
--                           may call returns any of it.
--   person_join_carry       new, internal: "Same person" carries tags, interests and the picture to the person kept, whatever kind of question
--                           it was. Called once, by agent_person_link_resolve; lead_person_join (063) is not replaced.
--   person_join_take        new, internal: takes every row a "Same person" writes, 083's own steps included, without waiting, before it writes any.
--   crm_tag_clean           new: every kind of space in a tag is one ordinary space, the characters nobody can see (no width, a soft hyphen,
--                           the marks that turn the direction of the writing) are gone, and an accent is stored one way. crm_tag_fold is that
--                           in lower case.
-- Replaced from their LIVE definitions (agent_person_link_resolve: from 083's; the three agent_..._double_join: from 097's) with only the lines marked 099 changed or added (same signature, security, search_path, grants);
-- md5 of each live body before:
--   contact_how_word 9c57ca1b157e19de94d93156d25e34ac, agent_contact_save f53ede07cdf1be3649aadfabf574bc63, agent_lead_create
--   c801a33c2398f894aaf899cf268d1eae, agent_lead_save e21127acedcc5f5e1b93acfd60c37bdd, agent_lead_person
--   5f8e7d706550b3d9b28186c055897be1, agent_leads 6539dcf97328d2d7981ea055b412f557, agent_lead_get 4a5577a249e10b888a048b9368b8843c,
--   agent_lead_use_record 6d5f14841e167080de2ed29b35a55461, agent_person_link_resolve 501e2fee05ad478c982b1d7bc99fd665 (as 083 leaves it), agent_person_archive
--   c7cef193fa13420bbb3bdc8367c47fe6, agent_person_get 41c7ebec3fb6504f598d6644a0163beb, contact_change_group
--   8e19d17d90a4370ad06d0fe490dab13c, contact_change_state 01f60f0e8eff318185c15e8e92f04cd3, contact_change_fits
--   0025f2c285a6e5e7bdb1148bebb84c1d, contact_change_can_undo 84a429e7f505be894678413be94dd137, agent_person_change_undo
--   d56a82bd5781ec1a5f284c0ee1b85bd9; and as 097 leaves them agent_person_double_join 06f44a8468555540368ac159210fdee7, agent_home_double_join
--   dc94219d4841d5512f27982ec17e6874, agent_goal_double_join 7b5664891f554a8f5b9885aadea9adb4
--
-- Read, not changed, because they are right as they are: agent_people (looks only at links a lead made), the timeline triggers (none reads
-- crm_property_links), property_person_roles (a view nothing uses), the owner lists on the lead, the First visit and the agreement (role
-- owner or vendor only). An interest in a home is a link with one of the three interest roles: it never reads as owning, never puts anyone
-- on a file, never starts a timeline, and never makes a lead.
--
-- The sales report's leads: the report's own functions are left alone (another thread is changing them). A lead whose came_from starts
-- "Dunedin sales report" READS as source sales_report while its own source is empty (lead_source_read).
--
-- Locks: one lead, then its people. agent_lead_sources locks its leads in id order and touches nobody. The person functions settle the
-- place first (its address lock, held with nothing else, and the home's own row for key share), then take the person's rows without waiting
-- (072's contact_take). The home's row is what a join of two homes (097) takes for itself: an interest saved, or put back, or an owner put back,
-- while its home is being joined into another waits for the join, then reads that the home is in Removed and is refused. Without it the row
-- landed on the home that had just gone, and was never seen again. In agent_person_change_undo it is taken before contact_take for the same reason
-- as the place: the join writes the people on the file, so a save holding a person must never be the one that waits for the home.
-- agent_person_link_resolve ("Same person"), one rule: ONE JOIN AT A TIME, THEN EVERYTHING AT ONCE OR NOTHING.
--   1. 083's lock (person-same). It is waited for, which is safe because nothing is held yet: two taps never meet each other's rows, and the
--      second reads what the first left.
--   2. person_join_take: every row the join is about to write or point at, for every kind of question, in one block that never waits. If any
--      of it is held elsewhere it lets go of all of it (not 1), pauses and tries again, and after about 2 s says "Busy, try again" with nothing kept.
--   3. The join. Every lock it asks for from here is one it holds already, at least as strongly: lead_person_join's (063, and 097's
--      person_join_rest, which is its last part: area reports are taken in 2 because that moves them now), 083's own take of the
--      open questions naming the newer record, and the two contact_take in 083's person_carry_no. Those stay as 083 has them: they
--      protect the join by themselves if 2 is ever changed, and here they find everything held, so they neither wait nor say Busy.
--   What comes across: a no (person_carry_no, on every join), then, only when the newer record is archived, its tags, interests and picture
--   (person_join_carry, before its links end); then the archive, and then the questions that named it.
-- So it never holds one row while waiting for another, whichever way round the other save goes: a file's, an agreement's or a lead's row and
-- then its link and its person (person_link), a person and then their link to the place, or a lead and then its people. Those saves simply wait
-- the moment the join takes. Then most land on the person kept. Some are refused instead: one made on the newer record's own page (a tag, an
-- interest, a number) says "Person not found", as that record is archived. And one matched only by a name, or saved against the newer record
-- while the join runs, can still land on the archived one, as on live today.
-- A new step in the join must have its rows taken in 2 (tests/leads-cards-race.js).
-- The check for doubles (097) is a second road to a join: it takes the same lock (person-same), then every row by its own double_take, without
-- waiting, and for each row in the portal calls agent_person_link_resolve, where 2 finds them held by itself already.
-- On live, before 099, the join takes them one by one: a save of the very row the question is about can deadlock with it, and person_link_pp
-- can swallow the error, so the file has the new name and the person silently doesn't. And answers to Questions before
-- we meet sent during the very moment of a join, which on live are filed with the duplicate, now wait for it (its row is one the join takes).

-- ── 0. After 083 ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- never holds the portal up: if a table it changes is busy it gives up after 5 seconds, and nothing is kept
set local lock_timeout = '5s';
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

-- ── 1. One source list ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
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

-- ── 2. A lead's source and signs ─────────────────────────────────────────────────────────────────────────────────────────────────────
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
-- as sent from the page: empty clears it, anything not on the list is refused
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

-- ── 3. Tags ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- every space, tab, line break and Unicode space (non-breaking, thin, ideographic and the rest) is one ordinary space, none at either end. Named
-- one by one because which of them "\s" finds depends on the database's locale (live reads a non-breaking space as one, plain C does not).
-- First the characters nobody can see go, as pasted words carry them: those with no width (U+200B to U+200D, U+2060, U+FEFF), the soft hyphen
-- (U+00AD) and the direction marks (U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069). Then an accent is one character with its letter (NFC),
-- so two tags that look the same are one. Everything here is immutable: crm_tags_fold is an index on it. The page and the mock
-- fold the same way (tagClean and tagFold in src/tiles-core.js, lcClean and lcFold in tests/mock.js)
create function public.crm_tag_clean(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(translate(normalize(translate(coalesce(t, ''), E'\u00ad\u200b\u200c\u200d\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2060\u2066\u2067\u2068\u2069\ufeff', ''), NFC), E'\t\n\x0b\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000', repeat(' ', 24)), ' +', ' ', 'g'), ' ')
$$;
create function public.crm_tag_fold(t text) returns text language sql immutable set search_path = public as $$
  select lower(public.crm_tag_clean(t))
$$;
create unique index crm_tags_fold on public.crm_tags (public.crm_tag_fold(name));
alter table public.crm_tags add constraint crm_tags_name_length check (length(btrim(name)) between 1 and 40);
comment on index public.crm_tags_fold is '099: "Church", "church" and " Church " are one tag.';

-- ── 4. Interested in: one more role ──────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_property_links drop constraint crm_property_links_role_check;
alter table public.crm_property_links add constraint crm_property_links_role_check check (role in ('owner', 'vendor', 'purchaser', 'prospective_buyer', 'tenant', 'landlord', 'occupier',
  'solicitor', 'broker', 'enquirer', 'open_home_attendee', 'neighbour', 'referrer', 'other', 'trustee', 'executor', 'contact', 'viewing'));

-- ── 5. A person's picture, and the changes kept ──────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_contacts add column card_doc_id uuid references public.property_documents(id) on delete set null;
comment on column public.crm_contacts.card_doc_id is '099: the photo Tim picked as their picture (agent_person_card); read only while it is still a picture filed with them (person_card_doc).';
create index crm_contacts_card_doc on public.crm_contacts (card_doc_id) where card_doc_id is not null;
alter table public.crm_contact_changes drop constraint crm_contact_changes_what_check;
alter table public.crm_contact_changes add constraint crm_contact_changes_what_check check (what in ('names', 'temperature', 'how_met', 'consent', 'notes', 'want', 'method_add', 'method_edit',
  'method_remove', 'method_main', 'method_opt_out', 'method_given', 'owns_add', 'owns_remove', 'around_add', 'around_remove', 'tag_add', 'tag_remove', 'interest_add', 'interest_remove', 'picture'));

-- ── 6. Reading helpers (internal) ────────────────────────────────────────────────────────────────────────────────────────────────────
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
-- newest first; a home whose property file is in Removed is left out until it is brought back
create function public.person_interests_json(p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'how', case x.role when 'enquirer' then 'enquired' when 'open_home_attendee' then 'open_home' else 'viewing' end,
      'on', x.started_on, 'property_id', x.property_id, 'address', p.address, 'profile_only', p.profile_only) order by x.started_on desc nulls last, x.created_at desc), '[]'::jsonb)
    from public.crm_property_links x join public.properties p on p.id = x.property_id
   where x.contact_id = p_contact and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing') and not public.property_is_removed(p.id)
$$;
-- everything a search finds a person by, in lower case: every name, firm, email and handle, and each number with nothing but its digits
-- (a +64 number the way it is dialled here too)
create function public.person_find_text(p_contact uuid) returns text language sql stable set search_path = public as $$
  select lower(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name, c.first_name, c.last_name, c.organisation_name,
    (select string_agg(case when m.kind in ('mobile', 'phone') then concat_ws(' ', n.d, case when n.d like '64%' then '0' || substr(n.d, 3) end) else m.value end, ' ')
       from public.crm_contact_methods m cross join lateral (select regexp_replace(m.value, '[^0-9]', '', 'g') d) n where m.contact_id = c.id)))
  from public.crm_contacts c where c.id = p_contact
$$;
-- what a tile needs beyond the row: Last touch is the newest call, visit, message, email or letter with anyone on the goal (a note or a
-- sighting is not a touch). Open tasks: this goal's, and any on its people that belong to no goal; task_ids so a person's tile over
-- several goals counts each once. Overdue: due before today, New Zealand time.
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

-- ── 7. The live functions that change ────────────────────────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.contact_how_word(h text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $$
  -- 099: the one source list's words (crm_sources)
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
  -- 060: a capture sent again with the same key (the phone never heard the first reply) is that lead, returned in the same shape with
  -- already_saved, and nothing is made or changed. Two sends of one key at once wait on the same lock, so the second sees the first.
  if ck is not null and ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That capture key is not right'; end if;   -- 060
  if ck is not null then perform pg_advisory_xact_lock(hashtext('lead-key:' || ck)); select jsonb_build_object('id', l.id, 'property_id', l.property_id, 'matched', l.property_id is not null, 'made', false, 'person', case when l.contact_id is null then null else jsonb_build_object('contact_id', l.contact_id, 'matched_by', 'record', 'doubt', null, 'kept_found', false) end, 'file', l.property_id is not null and not coalesce((select profile_only from public.properties where id = l.property_id), false), 'already_saved', true) into again from public.leads l where l.client_key = ck; end if;   -- 060
  if again is not null then return again; end if;   -- 060
  -- 061: "Add a goal" and "Start a lead": a goal for a person already on record, by their record (nothing retyped, no person_find)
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
      -- the same matching as the later save and the Appraisal and address flow: the same address written the same is that record; one
      -- written another way ("Rd" for "Road") is refused until Tim chooses it or says it is a different property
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
  -- Leads holds only what has no file yet: a lead at an address that is already a property file is "Now a property file" at once
  if pid is not null and not (select profile_only from public.properties where id = pid) then update public.leads set became_file_at = now() where id = lid; end if;
  if cid0 is not null then person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'contact_id', cid0)); else   -- 061
  if coalesce(btrim(p->>'name'), '') <> '' or coalesce(btrim(p->>'email'), '') <> '' or coalesce(btrim(p->>'phone'), '') <> '' or coalesce(btrim(p->>'social'), '') <> '' then
    person := public.agent_lead_person(lid, jsonb_build_object('as', 'main', 'name', p->>'name', 'email', p->>'email', 'email_got', coalesce(p->>'email_got', 'given'),
      'email_where', p->>'email_where', 'phone', p->>'phone', 'phone_got', coalesce(p->>'phone_got', 'given'), 'phone_where', p->>'phone_where',
      'social', p->>'social', 'social_label', p->>'social_label', 'social_got', coalesce(p->>'social_got', p->>'email_got', 'given'), 'social_where', coalesce(p->>'social_where', p->>'email_where')));
  end if;
  end if;   -- 061
  -- 061: a new person who may be someone already on record (agent_lead_person checks it, review F2): the doubt waits on this lead for Tim's tap
  if person is not null and person->>'doubt' is not null then person := person || jsonb_build_object('doubt_contact', (select x.doubt_contact_id from public.person_links x where x.source = 'lead' and x.source_id = lid)); end if;   -- 061
  -- file: the place is already a property file (the page then keeps a screenshot off it and says where to add it)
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
      -- 061: a place that is not a property file (on your leads, or on someone's profile) is offered: "Use that record" (agent_lead_use_record)
      if other.id is not null and other.profile_only then raise exception 'That address is already on record as "%", a place that is not a property file. Use that record, so the place keeps one record', other.address; end if;   -- 061
      if other.id is not null then raise exception 'That address is already on record as "%". Close this lead and capture it again from that address, so the place keeps one record', other.address; end if;
    end if;
    k0 := public.sales_prop_key(pr.address); k1 := public.sales_prop_key(a);
    update public.properties set address = a where id = pr.id;
    -- place notes written from this lead move with its property; notes that were on the old address before (no lead_id) stay put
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
      -- only a number or a message handle: a person whose name isn't known yet (never named after the number); shown "Name not known"
      insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'lead', 'unknown', 'lead') returning id into cid;
      mb := 'new';
    else
      select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc
        from public.person_find(nm, null, em, l.property_id, true, 'lead') x;
      if cid is null then raise exception 'Add a name or an email'; end if;
      -- a person known only by an email isn't named after it either
      if mb = 'new' then update public.crm_contacts set relationship = 'lead', display_name = case when nm = '' then '' else display_name end where id = cid; end if;
    end if;
  end if;
  -- 099: someone made new here, to connect with or as an owner, was met the way the lead came in; someone already on record never changes
  if mb = 'new' and a in ('main', 'owner') and l.source is not null then update public.crm_contacts set how_met = l.source where id = cid and how_met is null; end if;   -- 099
  -- an avenue sent that the person already has marked found keeps that mark; the page says so
  fnd := array(select x.id from public.crm_contact_methods x where x.contact_id = cid and x.got = 'found');
  if em <> '' then kf := public.lead_method(cid, 'email', em, null, coalesce(p->>'email_got', 'given'), p->>'email_where', null) = any(fnd); end if;
  if ph <> '' then kf := public.lead_method(cid, 'phone', ph, null, coalesce(p->>'phone_got', 'given'), p->>'phone_where', null) = any(fnd) or kf; end if;
  if so <> '' then kf := public.lead_method(cid, 'social', so, p->>'social_label', coalesce(p->>'social_got', 'given'), p->>'social_where', null) = any(fnd) or kf; end if;
  -- 061 (review F2): a new person made here, to connect with or as another owner, who may be someone already on record: the doubt waits for Tim's tap (never joined, never refused)
  if mb = 'new' and dbt is null and a in ('main', 'owner') then select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x; end if;   -- 061
  if a = 'main' then
    -- "the person to connect with instead": the first person's owner link from this lead ends, so they are no longer offered at the First
    -- visit or made a contact on connect (Tim adds them back as another owner if they still own it)
    if l.contact_id is not null and l.contact_id <> cid and l.property_id is not null then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date)
       where contact_id = l.contact_id and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
    -- 061: and they come off this lead's people (their own person_links row with them); the new person is on it, connect first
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
    -- only a link that came from a lead is made or reopened here; a link a file ended (a former owner) stays ended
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
      -- 061: the person's relationship (the Connected mark), the goal's people with their parts, and any "Same person?" waiting on them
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
    -- 061: a touch is logged once on a person and shows on all their goals: this goal's own touches and every touch with any of its people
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
    -- 061: the people on this goal with their parts, each one's lead or contact state, and any "Same person?" waiting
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
  -- the owner links this lead made go with it (a link a file ended stays ended)
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
  select o.contact_id, tg.id, 'owner', true, current_date, 'lead' from public.crm_property_links o
   where o.property_id = old.id and o.role = 'owner' and o.is_current and o.source = 'lead'
  on conflict (contact_id, property_id, role) do update set
    is_current = case when x.source = 'lead' then true else x.is_current end,
    ended_on = case when x.source = 'lead' then null else x.ended_on end;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and source = 'lead';
  -- 099: whoever was interested in the old place was interested in this one: one record for the place, the later date kept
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

-- "Same person", when the record joined away has nothing left and is archived: its tags, the homes it was interested in (the later date for the
-- same how and home) and its picked picture come across to the one kept. The one place this is done, for every kind of question (a lead's,
-- a property file's, an agreement's, an offer's, a lawyer's link, Questions before we meet, The Quiet List). The picture only when the kept
-- person has none picked and the photo is filed with them now: lead_person_join moves the duplicate's photos (063), the other kinds leave
-- them with the archived record, so there the kept person's picture stays as it is.
create function public.person_join_carry(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, notes, source)
  select p_target, x.property_id, x.role, true, x.started_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.role in ('enquirer', 'open_home_attendee', 'viewing') and x.is_current
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null;
  update public.crm_contacts t set card_doc_id = d.card_doc_id from public.crm_contacts d where t.id = p_target and d.id = p_dup and t.card_doc_id is null and public.person_card_fits(p_target, d.card_doc_id);
end $$;

-- Takes every row "Same person" is about to write, before it writes any, without waiting (the way of 072's contact_take, which can't be used here:
-- it knows neither an agreement's rows nor a lead's, and the weaker lock it takes on a person would have to be made stronger by
-- lead_person_join, which can deadlock). If any is held elsewhere everything goes, it pauses and tries again (8 tries, 7 pauses of jittered
-- 0.05 to 0.4 s, about 2 s in all), then "Busy, try again" with nothing kept. The question's row comes first and is let go between tries, so a
-- save of the row it is about, which waits on it, gets through. Everyone it may write is taken FOR UPDATE, as in lead_person_join: a save that
-- has just added a number, a link, a question or anything else pointing at one of them has finished, or waits; so nothing new can be linked
-- to them, and the rows read after that are all there are. Called with 083's lock (person-same) held, so two joins never meet here.
create function public.person_join_take(p_link uuid) returns void language plpgsql set search_path = public as $$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      -- their links, and the open questions that name the newer one (083 answers those, or has them name the one kept)
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      -- the places the links are to (agent_lead_use_record holds a place, then its links), and the picture picked for the newer one
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      -- the newer one's own rows on files and Questions before we meet: person_carry_no (083) takes them for the archive, by contact_take (072)
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      -- the row the question is about, and for an agreement the file's rows its save writes too (agreement_person_after)
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        -- lead_person_join: this lead and any other either is on or told Tim about, and what goes with the duplicate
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
      -- an agreement: whoever the file's rows are linked to, and their links to places (merge_property_person saves the file's row, and
      -- person_link_pp then writes its person: their names, a number, their link to the place). A goal: whoever it is connected with, who may be
      -- neither of the two (lead_stamp_connected writes the day they became a contact)
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      -- person_find's own lock for each email of theirs (and for an agreement the emails on its rows, and its name): someone being found by it
      -- now is linked first, or is found after the join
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
  -- 099: an interest in a home (enquired, open home, private viewing) is not being on its file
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
  -- (review 4) the other person archived since
  if ch.what = 'around_remove' and exists (select 1 from public.crm_contacts o where o.archived_at is not null and o.id <> ch.contact_id
       and o.id::text in (ch.before->>'from_contact_id', ch.before->>'to_contact_id')) then return false; end if;
  -- 099: the tag has gone; the home has gone, or has no address now (its lead moved to another record), or is in Removed, or they have the
  -- same interest there again; the picture is not theirs now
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
  -- (review 3) an email given back (the Undo of a removal or an edit) holds person_find's own lock for it too, as agent_contact_method does
  if ch.what in ('method_remove', 'method_edit') and coalesce(b->>'kind', '') = 'email' and btrim(coalesce(b->>'value', '')) <> '' then ky := 'lw0-person:' || lower(btrim(b->>'value')); end if;
  if ch.what in ('owns_remove', 'interest_remove') then perform 1 from public.properties where id = (b->>'property_id')::uuid for key share; end if;   -- 099: the home a link goes back to: one being joined into another (097) finishes first, so the checks below read what it left. Before the person's rows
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

-- ── 7b. The check for doubles (097): joining two people, two homes or two goals ───────────────────────────────────────────────────────
-- From 097's text, with only the lines marked 099 added. 097 already copies tags to the person kept, moves the photos, and has the kept goal take
-- the other's picture. Added: an interest in a home keeps the later date (097 kept the earlier, or the kept home's own), the picture picked for
-- a person comes across whether or not a question links them, and a goal's source and signs come across. Their rows are already held: each is on a
-- row double_take has (crm_contacts, crm_property_links, crm_contact_tags, leads). A mark of the pair (double_mark) reads whole rows, so a
-- change to a tag, an interest, a picture, a source or a sign between looking and tapping is seen.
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
  -- what moves, and the kept record as it was: kept on the one that goes, enough to put it back by hand
  moved := public.double_moving('person', p_go);
  kept := jsonb_build_object('record', to_jsonb(k) - 'custom' - 'external_ids',
    'methods', (select jsonb_agg(to_jsonb(x)) from public.crm_contact_methods x where x.contact_id = p_keep), 'places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_keep),
    'tags', (select jsonb_agg(x.tag_id) from public.crm_contact_tags x where x.contact_id = p_keep),
    'shared_goals', (select jsonb_agg(to_jsonb(x)) from public.lead_people x where x.contact_id = p_keep and x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go)),
    'their_places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_go));
  words := public.person_join_words(p_go, p_keep);
  -- where each of them is linked now: a link the kept person's own file ended is never started again by the other record's lead
  select coalesce(jsonb_agg(jsonb_build_object('p', x.property_id, 'r', x.role, 'on', case when y.id is null then x.is_current when y.is_current then true else x.is_current and (coalesce(x.source, '') not in ('lead', 'relab_tim') or coalesce(y.source, '') in ('lead', 'relab_tim')) end,
      'started', least(x.started_on, y.started_on), 'ended', case when y.id is null then x.ended_on else y.ended_on end, 'notes', coalesce(nullif(y.notes, ''), x.notes), 'source', coalesce(y.source, x.source))), '[]'::jsonb) into places
    from public.crm_property_links x left join public.crm_property_links y on y.contact_id = p_keep and y.property_id = x.property_id and y.role = x.role where x.contact_id = p_go;
  places := (select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(places) e where e->>'r' not in ('enquirer', 'open_home_attendee', 'viewing'));   -- 099: an interest in a home goes with person_join_carry, below

  -- the ways to reach them, with an opt-out or a bounce on either staying on
  insert into public.crm_contact_methods as t (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
    select p_keep, x.kind, x.label, x.value, x.value_norm, false, x.opted_out_at, x.bounced_at, x.source, x.got, x.found_where, x.found_on from public.crm_contact_methods x where x.contact_id = p_go
    on conflict (contact_id, kind, value_norm) do update set opted_out_at = coalesce(t.opted_out_at, excluded.opted_out_at), bounced_at = coalesce(t.bounced_at, excluded.bounced_at) where (t.opted_out_at is null and excluded.opted_out_at is not null) or (t.bounced_at is null and excluded.bounced_at is not null);
  -- the same email, noticed on one and given on the other: given
  update public.crm_contact_methods t set got = x.got from public.crm_contact_methods x where t.contact_id = p_keep and x.contact_id = p_go and t.kind = 'email' and x.kind = 'email' and t.value_norm = x.value_norm and t.got = 'found' and x.got is distinct from 'found';
  update public.crm_contact_methods t set opted_out_at = (select min(z.opted_out_at) from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone'))   -- a mobile kept as a phone is one number
   where t.contact_id = p_keep and t.kind in ('mobile', 'phone') and t.opted_out_at is null and exists (select 1 from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone') and z.opted_out_at is not null);
  update public.crm_contact_methods t set is_primary = true where t.id in (select distinct on (case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end) x.id from public.crm_contact_methods x where x.contact_id = p_keep
     and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.is_primary and (z.kind = x.kind or (z.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone'))))
     and x.kind in ('email', 'mobile', 'phone') order by case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end, x.created_at, x.id);

  -- blanks on the kept record are filled; what differs goes to the notes. The higher of the two standings stays, or a goal already connected would
  -- read as not; an opt-out, "do not contact" or a death on either stays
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

  -- their no to emails, by 083's one rule: a no on the record that goes, or on an address of theirs, wins over a yes here, with its line in the history
  perform public.person_carry_no(p_go, p_keep);

  -- everything of theirs that isn't one goal's (063's own lines)
  -- 086: "Not sent after all" puts back the last contact before that send. With two people's reports now one person's, each send remembers the
  -- latest real contact before it: never another send, which could be taken back too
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
  -- each row in the portal that is them, by the "Same person?" answer itself; a question about somebody else is asked again
  loop
    i := i + 1; if i > 2000 then raise exception 'Too much on this record to join'; end if;
    select * into l from public.person_links where contact_id = p_go order by case when source in ('lead', 'lead_person') then 1 else 0 end, created_at, id limit 1; exit when not found;
    update public.person_links set doubt = coalesce(doubt, 'Joined by Tim'), doubt_contact_id = p_keep where id = l.id;
    perform public.agent_person_link_resolve(l.id, true);
    if l.doubt is not null and (l.doubt_contact_id <> p_keep or l.doubt like 'This name looks like more than one person%') then   -- 083: one that asks him to split a name stays
      update public.person_links set matched_by = l.matched_by, doubt = l.doubt, doubt_contact_id = nullif(l.doubt_contact_id, p_keep), resolved_at = null, resolved_by = null where id = l.id and contact_id = p_keep; end if;
  end loop;
  -- a goal that names them with no such row
  for ld in select x.lead_id from public.lead_people x where x.contact_id = p_go union select x.id from public.leads x where x.contact_id = p_go loop perform public.lead_person_join(ld, p_go, p_keep); end loop;
  for ld in select x.id from public.leads x where x.contact_id = p_keep loop perform public.lead_stamp_connected(ld); end loop;
  -- a question that named the one that went: about the two of them it is answered (one that lead_person_join moved here with its goal names the one kept); about anyone else it now names the one kept
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = me, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep) and doubt not like 'This name looks like more than one person%';
  update public.person_links set doubt_contact_id = null, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep);   -- 083: the one that asks him to split a name, asking about nobody else
  update public.person_links set doubt_contact_id = p_keep, updated_at = now() where doubt_contact_id = p_go;
  -- the rest of the list in double_known
  update public.first_visit_people x set contact_id = p_keep where x.contact_id = p_go and not exists (select 1 from public.first_visit_people y where y.first_visit_id = x.first_visit_id and y.contact_id = p_keep);
  update public.property_people set contact_id = p_keep where contact_id = p_go;
  update public.agreement_people x set contact_id = p_keep where x.contact_id = p_go and x.signed_at is null and exists (select 1 from public.agreements a where a.id = x.agreement_id and a.status = 'draft');
  update public.qa_answers set contact_id = p_keep where contact_id = p_go;
  update public.ql_listings set vendor_contact_id = p_keep where vendor_contact_id = p_go;
  update public.report_signups set contact_id = p_keep where contact_id = p_go;
  -- the places, once, as worked out above; theirs then end
  for r in select x.* from jsonb_to_recordset(places) x(p uuid, r text, "on" boolean, started date, ended date, notes text, source text) loop
    insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source) values (p_keep, r.p, r.r, r."on", r.started, case when r."on" then null else coalesce(r.ended, current_date) end, r.notes, r.source)
    on conflict (contact_id, property_id, role) do update set is_current = excluded.is_current, started_on = excluded.started_on, ended_on = excluded.ended_on, notes = excluded.notes;
  end loop;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_go and is_current;
  -- archived, saying which it joined (archived_by empty is how 061 knows a joined record, and never brings one back)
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
  -- photos and documents Tim filed (a signed one would have stopped the join): the row moves, the file stays where it is
  perform set_config('app.home_join', 'on', true);
  update public.property_documents set property_id = p_keep where property_id = p_go;
  perform set_config('app.home_join', 'off', true);
  -- drafts
  update public.appraisal_views set property_id = p_keep where property_id = p_go and status <> 'sent';
  update public.record_shelf set kept = kept - 'with_property' where kind = 'appraisal' and record_id in (select v.id from public.appraisal_views v where v.property_id = p_keep) and kept->>'with_property' = p_go::text;
  if not held and public.home_appointment_off(p_keep, p_go) = '' then update public.prelistings set property_id = p_keep where property_id = p_go; end if;
  -- people not already on the one kept, and never one taken off a file. Each row's link to its person is held still while the file changes (072)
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
  -- who owns it, and was: copied where the home kept doesn't have that person in that part already, then ended on the one that goes
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
    select x.contact_id, p_keep, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.property_id = p_go on conflict (contact_id, property_id, role) do nothing;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = p_go and is_current;
  -- goals, steps, calls and visits, what people want, and answers Tim filled in
  update public.leads set property_id = p_keep, place = left(btrim(kp.address), 300), became_file_at = case when not kp.profile_only and became_file_at is null and status = 'open' then now() else became_file_at end where property_id = p_go;
  update public.crm_tasks set property_id = p_keep where property_id = p_go;
  update public.crm_communication_links x set property_id = p_keep where x.property_id = p_go
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = p_keep and y.contact_id is not distinct from x.contact_id and y.role = x.role);
  update public.crm_profiles set property_id = p_keep where property_id = p_go;
  update public.qa_answers x set property_id = p_keep, source_ref = case when x.source_ref = p_go then p_keep else x.source_ref end where x.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x.question_key and y.contact_id is not distinct from x.contact_id)
     and (x.question_key <> 'wd_in_mind' or x.by_vendor or x.id in (select (public.buyers_words_row(p_go, q.who)).id from (select null::uuid who union all select y.id from public.property_people y where y.property_id in (p_go, p_keep) and y.role <> 'former') q))
     and not (x.source_ref = p_go and exists (select 1 from public.qa_answers y where y.question_key = x.question_key and y.source = x.source and y.source_ref = p_keep));   -- 085: the words its page shows, not older ones beneath them, nor a second answer kept under the home itself
  -- 085 finds who they had in mind through the person or the visit it was written under. Where that stays on the file that goes, it is kept
  -- under the same person on the home kept, else under the home itself; if there are words there already, it stays with its file
  for r in select a.id, vp.first_visit_id fv, g.id gid, g.property_id gp, g.contact_id gc, btrim(g.email) ge, public.norm_name(g.legal_name) gn from public.qa_answers a
             left join public.first_visit_people vp on vp.id = a.source_ref left join public.property_people g on g.id = coalesce(vp.property_person_id, a.source_ref)
            where a.property_id = p_keep and a.question_key = 'wd_in_mind' and not a.by_vendor
              and (g.property_id = p_go or exists (select 1 from public.first_visits f where f.property_id = p_go and f.id in (vp.first_visit_id, a.source_ref))) order by a.answered_at desc, a.id loop
    lk := case when r.gp = p_keep then r.gid else (select k.id from public.property_people k where k.property_id = p_keep and k.role <> 'former' and ((r.gc is not null and k.contact_id = r.gc) or (r.ge <> '' and lower(btrim(k.email)) = lower(r.ge))
       or (r.gn <> '' and public.norm_name(k.legal_name) = r.gn and (r.ge = '' or btrim(k.email) = ''))) order by k.position, k.id limit 1) end;
    if (public.buyers_words_row(p_keep, lk)).id is not null then
      update public.qa_answers set property_id = p_go where id = r.id;
    else
      -- older words on the file that goes may still hold that place (an earlier join left them): they stay there without it
      update public.qa_answers y set source_ref = null from public.qa_answers a where a.id = r.id and y.id <> r.id and y.question_key = a.question_key and y.source = a.source and y.source_ref = coalesce(lk, p_keep) and y.property_id is distinct from p_keep;
      update public.qa_answers set source_ref = coalesce(lk, p_keep) where id = r.id;
    end if;
  end loop;
  -- area reports, as a save that points one at another home does it (086): what it gave the other profile is forgotten, so it only ever fills a blank here
  update public.area_reports set property_id = p_keep, gave = '{}'::jsonb where property_id = p_go;
  -- notes about the home are kept by address: under the kept home's own when it has a whole one
  k0 := public.sales_prop_key(gp.address); k1 := public.sales_prop_key(kp.address);
  if k0 is not null and k1 is not null and k0 <> k1 and not exists (select 1 from public.properties o where o.id <> p_go and public.sales_prop_key(o.address) = k0) then update public.property_notes set prop_key = k1 where prop_key = k0; end if;
  -- a goal's place that isn't a file yet is made one first (059 keeps a goal's place off the shelf); then Removed, by the one way there is
  if gp.profile_only then update public.properties set profile_only = false where id = p_go; end if;
  perform public.agent_property_shelve(p_go, 'remove');
  -- the Diary's pointer, when its migration is there: a note written with no signal for the home that went lands on the one kept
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
  -- one open step to a goal (069's reminders count as one): the kept goal's stays, and the other's goes into the notes
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  -- people not already on it, never as the one to connect with first (that is the person both goals are for)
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
  -- blanks on the kept goal are filled; what differs goes into its notes under a dated line
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if public.lead_source_read(k.source, k.came_from) <> public.lead_source_read(g.source, g.came_from) then o := o || ('source: ' || public.contact_how_word(public.lead_source_read(g.source, g.came_from))); end if;   -- 099: as each one reads, a sales report goal by its words
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  -- 099: a source it had none of is filled, and what tipped him off on either stays. A sales report goal with no source set is one by its words (came_from):
  -- where those come across (next, the kept one having none) they say so by themselves and nothing is set; where the kept one has words of its own they
  -- can't, so the source is set, or the goal would stop reading as the sales report on Leads (the report's own functions go by came_from, as they did)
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

-- ── 8. Suggested sources: Tim's ticks, all or nothing ────────────────────────────────────────────────────────────────────────────────
-- p: [{id, source}]. A lead that already has a source keeps it (saved counts only the ones set). Any row that is wrong saves nothing.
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

-- ── 9. Tags ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
create function public.agent_tags() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'people', (select count(*) from public.crm_contact_tags x join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
      where x.tag_id = t.id)) order by lower(t.name), t.id), '[]'::jsonb) from public.crm_tags t);
end $$;
-- on: the tag with that name however it is typed ("church" is Church), made when there is none; off: taken off them, the tag stays for
-- the others. Already on, or not on: nothing changes and nothing is kept. Contact chips saves "who they are" through this too.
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

-- ── 10. Interested in ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- add {how: enquired | open_home | viewing, on (today when left out), property_id | address | for_sale_id, different}; remove {remove, id}.
-- One record per property: the same address is that record; one written another way is refused until Tim chooses it (the refusal's detail
-- says which: "property:<id>") or says it is a different property, as quick capture does; a new place is a profile only, never a file.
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

-- ── 11. Their picture ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- as agent_lead_card, for a photo or screenshot filed with that person; p_doc null takes it off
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

-- ── 12. People as tiles ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- everyone not archived and not only on removed property files, leads included, by name. homes: the places they are linked to other than
-- by an interest (a lawyer's files are not their homes). leads: the goals they are on, open first, with what a tile's picture needs.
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

-- ── 13. Grants ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Tim's functions: signed-in users only (each checks is_agent first)
revoke all on function public.agent_lead_sources(jsonb), public.agent_tags(), public.agent_person_tag(uuid, text, boolean), public.agent_person_interest(uuid, jsonb),
  public.agent_person_card(uuid, uuid), public.agent_people_cards() from public, anon;
grant execute on function public.agent_lead_sources(jsonb), public.agent_tags(), public.agent_person_tag(uuid, text, boolean), public.agent_person_interest(uuid, jsonb),
  public.agent_person_card(uuid, uuid), public.agent_people_cards() to authenticated;
-- the lists the checks and the tag index use: fixed words only, and whoever may write those tables must be able to run them
revoke all on function public.crm_sources(), public.lead_sign_keys(), public.lead_signs_ok(text[]), public.crm_tag_clean(text), public.crm_tag_fold(text) from public, anon;
grant execute on function public.crm_sources(), public.lead_sign_keys(), public.lead_signs_ok(text[]), public.crm_tag_clean(text), public.crm_tag_fold(text) to authenticated, service_role;
-- internal: nobody calls these directly
revoke all on function public.lead_source_in(text), public.lead_signs_in(jsonb), public.lead_source_read(text, text), public.person_card_fits(uuid, uuid), public.person_card_doc(uuid),
  public.person_tags_json(uuid), public.person_interests_json(uuid), public.person_find_text(uuid), public.lead_tile_json(uuid),
  public.person_join_carry(uuid, uuid), public.person_join_take(uuid) from public, anon, authenticated;
