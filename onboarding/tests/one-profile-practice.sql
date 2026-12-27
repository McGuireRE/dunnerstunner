-- Rollback test for migrations 105 (one profile) and 106 (the circle and header pictures). Run with onboarding/tests/one-profile-rollback.js, which
-- puts both migrations inside the block, runs the checks and then raises, which undoes it all. Needs 099 and 082 applied first (locally:
-- tests/one-profile-build.sh makes op_tpl). The answer is the message: "ok" and a count; anything after "WRONG" is a check that failed.
-- Made-up people only (Rbop names, example.com emails, 021 000 numbers). Nothing sends email or texts; a row in storage.objects stands in for a file.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n int := 0; r jsonb; r2 jsonb; x text; i int; js text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rbop-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  sha text := repeat('ab', 32); base jsonb; after0 jsonb;
  l1 uuid; l2 uuid; l3 uuid; p1 uuid; p2 uuid; mere uuid; sam uuid; ana uuid; kept uuid; dup uuid; s1 uuid; s2 uuid; t1 uuid; t2 uuid; t3 uuid; f uuid; pf uuid;
  k uuid[] := array(select gen_random_uuid() from generate_series(1, 8)); d uuid[] := '{}'; dd3 uuid[]; kk3 uuid[]; clip uuid := gen_random_uuid(); dd uuid; upd timestamptz;
begin
  -- what must be exactly as it was once both are applied
  base := jsonb_build_object('contacts', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.crm_contacts c), 'homes', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.properties c),
    'docs', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.property_documents c), 'leads', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.leads c),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('double_known', 'agent_people_cards')),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal));
  x := (select max(oid)::text from pg_proc); upd := null;
  execute $mig$-- 105 (holding number: the next free one is taken at go-live). ONE PROFILE PER PERSON AND PER PROPERTY.
-- Brief: onboarding/ONE-PROFILE-PLAN.md. Written ahead of the screens; NOT applied anywhere but a local copy.
-- Needs 099 (person_find_text, agent_people_cards) live first. 107 (lockedon_on) too. Additive: seven new functions (one internal), and one line in agent_people_cards, whose goals now
-- say why they closed (closed_reason), so the page can leave out one joined to another. No table, column, check, trigger or policy changes, and
-- nothing stored changes when it is applied.
--
-- The Lead tag is not stored. A person carries it while crm_contacts.relationship is 'lead' and a goal of theirs is open; a home while it is
-- profile only and a seller goal on it is open and not yet a file. The one place that says so is src/lead-tag-core.js, from what these
-- functions, agent_leads and agent_people_cards answer. So nothing can drift: "I've connected", closing, reopening, a First visit or an
-- appraisal move the tag by themselves.

-- ── 1. A person's sign-ups (sale texts, the report), whichever goal they sit on ──────────────────────────────────────────────────────
-- agent_report_signups answers by lead. Here: the sign-ups made by this person, following each "Same person" join (person_kept, 063), so
-- two people on one goal never see each other's texts and a sign-up on a joined record is found from the one kept.
create function public.agent_person_signups(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  return (with mine as (select s.id, s.lead_id from public.report_signups s where s.contact_id is not null and s.lead_id is not null and public.person_kept(s.contact_id) = p_contact)
    select coalesce(jsonb_agg(e || jsonb_build_object('lead_id', g.lead_id) order by e->>'created_at' desc, e->>'id'), '[]'::jsonb)
      from (select distinct lead_id from mine) g cross join lateral jsonb_array_elements(public.agent_report_signups(g.lead_id)) e
     where (e->>'id') in (select m.id::text from mine m));
end $$;

-- ── 2. Back to a lead: Undo on "I've connected", and Tim tagging a contact himself ───────────────────────────────────────────────────
-- p: { temperature } puts back how warm they were (connecting makes them dormant). Connected within the last day is an undo: the day they
-- became a contact goes too, and the sales report reminders that connecting ticked off come back. Longer ago, that day is kept.
-- p: { tasks: [ids] } names the reminders that were open when he tapped "I've connected", so Undo brings them back for someone who was a contact
-- long before too: only this person's sales report reminders, done within the last day.
-- Never someone on an agreement, a customer or a client, and only with an open goal (without one there is nothing to put on Leads).
-- Locks: every row it changes at once, without waiting, and tries again (the taps on leads and people lock in opposite orders).
create function public.agent_person_lead(p_contact uuid, p jsonb default '{}') returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; lids uuid[]; lid uuid; tmp text; undo boolean; n int := 0; was uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(coalesce(p, '{}'::jsonb)) <> 'object' then raise exception 'Nothing to save'; end if;
  tmp := nullif(p->>'temperature', '');
  if tmp is not null and tmp not in ('dormant', 'warming', 'timeframe', 'in_transaction') then raise exception 'Choose how warm they are from the list'; end if;
  begin was := array(select (e #>> '{}')::uuid from jsonb_array_elements(case when jsonb_typeof(p->'tasks') = 'array' then p->'tasks' else '[]'::jsonb end) e); exception when others then raise exception 'Reminder not found'; end;
  for i in 1 .. 8 loop
    begin
      select * into c from public.crm_contacts where id = p_contact for update nowait;
      lids := array(select l.id from public.leads l where l.contact_id = p_contact and l.status = 'open' order by l.id for no key update nowait);
      perform 1 from public.crm_tasks t where t.lead_id = any (lids) and t.source like 'report\_trail:%' order by t.id for no key update nowait;
      exit;
    exception when lock_not_available then
      if i = 8 then raise exception 'That was busy for a moment. Please tap again.'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if c.status in ('do_not_contact', 'deceased') then raise exception 'They are marked %, so they stay off Leads', case c.status when 'deceased' then 'as having died' else 'do not contact' end; end if;
  if c.relationship in ('customer', 'client') then raise exception 'They are a %, so they can''t be a lead', c.relationship; end if;
  if exists (select 1 from public.agreement_people a where a.contact_id = p_contact) then raise exception 'They are on an agreement, so they stay a contact'; end if;
  if not exists (select 1 from public.leads l where l.status = 'open' and (l.contact_id = p_contact or exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = p_contact))) then
    raise exception 'Add a goal for them first'; end if;
  if c.relationship = 'lead' then return jsonb_build_object('contact_id', c.id, 'relationship', 'lead', 'temperature', c.temperature, 'again', true); end if;
  undo := c.contact_since is not null and c.contact_since > now() - interval '1 day';
  update public.crm_contacts set relationship = 'lead', temperature = coalesce(tmp, temperature), contact_since = case when undo then null else contact_since end where id = p_contact;
  -- lead_stamp_connected (061) clears a goal's connected day while its person to connect with first is a lead
  foreach lid in array lids loop perform public.lead_stamp_connected(lid); n := n + 1; end loop;
  -- report_trail_stop (069) ticks a reminder off at the same instant the person became a contact, so that instant finds only those
  -- (a goal has one open step at most: the latest ticked, and only where none is open now)
  update public.crm_tasks set done_at = null where id in (select distinct on (t.lead_id) t.id from public.crm_tasks t where t.lead_id = any (lids) and t.source like 'report\_trail:%'
    and ((undo and t.done_at = c.contact_since) or (t.id = any (was) and t.done_at > now() - interval '1 day'))
    and not exists (select 1 from public.crm_tasks o where o.lead_id = t.lead_id and o.done_at is null) order by t.lead_id, t.done_at desc, t.id);
  return jsonb_build_object('contact_id', p_contact, 'relationship', 'lead', 'temperature', coalesce(tmp, c.temperature), 'goals', n, 'undone', undo);
end $$;

-- ── 2b. Whether the quick Call, Text and Email buttons may show for them ──────────────────────────────────────────────────────────────
-- None for someone marked do not contact or as having died, with a do-not-contact in Prospecting that still stands (103; but not the one People's
-- own mark made, once Tim has taken that mark off: it holds only their letters then, 107. Archiving can wipe a mark from before 107, and leaves
-- only that stop to tell of it, so it still counts where nothing says he took the mark off), or with a mark of
-- LockedOn's, answered or waiting to be (107). Email: not after a no to emails. text_no: their numbers that asked the sale texts to stop (071), and any mobile written
-- in a way that can't be checked against those.
-- Which number or email, and whether each one is open, is the page's, from agent_person_get. Only an answer that says yes shows a button.
create function public.agent_person_reach(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts; ok boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.crm_contacts where id = p_contact and archived_at is null;
  if c.id is null then raise exception 'Person not found'; end if;
  ok := c.status not in ('do_not_contact', 'deceased') and not exists (select 1 from public.outreach_stops s where s.contact_id = c.id and s.lifted_at is null and (s.kind <> 'status' or coalesce(s.why, '') like 'The same person as %'
      or not exists (select 1 from public.crm_contact_changes h where h.contact_id = c.id and h.what = 'consent' and h.at >= s.created_at and h.label like 'You took %do not contact off%')))
    and coalesce((public.lockedon_on(c.id)).state, '') not in ('matched', 'check')
    -- his Undo of taking the mark off, or of saying they aren't who LockedOn meant, puts back their no and not the mark (072's Undo knows only the no): hidden till he marks them and takes it off, or records a yes.
    -- (The no a mark made says so in its source, whichever way it came back; where their own no was there first, only the undone row tells)
    and not (c.marketing_consent = 'opted_out' and (public.lockedon_ours(c.consent_source) or exists (select 1 from public.crm_contact_changes h where h.contact_id = c.id and h.what = 'consent' and h.label ~ '^You (took .*do not contact off|said they are not the person LockedOn marked)'
      and exists (select 1 from public.crm_contact_changes u where u.undo_of = h.id)
      and not exists (select 1 from public.crm_contact_changes l where l.contact_id = c.id and l.what = 'consent' and l.id <> h.id and l.at >= h.at and (l.label ~ '^You (took .*do not contact off|said they are not the person LockedOn marked)' or l.after->>'state' <> 'opted_out') and l.undo_of is null
        and not exists (select 1 from public.crm_contact_changes u where u.undo_of = l.id)))));
  return jsonb_build_object('ok', ok, 'email', ok and c.marketing_consent is distinct from 'opted_out',
    'text_no', (select coalesce(jsonb_agg(m.id order by m.id), '[]'::jsonb) from public.crm_contact_methods m where m.contact_id = c.id and ((m.kind = 'mobile' and public.report_text_e164(m.value) is null)
      or (m.kind in ('mobile', 'phone') and public.text_stopped(public.report_text_e164(m.value))))));
end $$;

-- ── 3. One property's profile: who is on it, its goals, who was interested ───────────────────────────────────────────────────────────
-- internal: everyone on a property, each once (following joins), from the property file's people, the links and the goals. how: every way they
-- are on it. now: false when every way has ended. A name on a file with no person record comes with no id, as it can't be opened.
create function public.property_people_all(p_property uuid) returns jsonb language sql stable set search_path = public as $$
  with raw as (
    select public.person_kept(x.contact_id) cid, x.legal_name nm, case coalesce(x.role, 'owner') when 'former' then 'owner' else coalesce(x.role, 'owner') end how, coalesce(x.role, 'owner') <> 'former' cur, false first, 0 rk, x.created_at at
      from public.property_people x where x.property_id = p_property
    union all
    select public.person_kept(x.contact_id), null, x.role, x.is_current, false, 2, x.created_at from public.crm_property_links x
     where x.property_id = p_property and x.role not in ('enquirer', 'open_home_attendee', 'viewing', 'prospective_buyer')
    union all
    select public.person_kept(lp.contact_id), null, lp.part, l.status = 'open', lp.connect_first and l.status = 'open', 1, lp.created_at from public.leads l join public.lead_people lp on lp.lead_id = l.id where l.property_id = p_property and l.closed_reason is distinct from 'joined'),
  one as (select cid, case when cid is null then lower(btrim(coalesce(nm, ''))) end k, min(nm) nm, array_agg(distinct how) hows, bool_or(cur) cur, bool_or(first) first, min(rk) rk, min(at) at from raw
     where cid is not null or btrim(coalesce(nm, '')) <> '' group by 1, 2)
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, o.nm, ''), 'relationship', c.relationship, 'how', to_jsonb(o.hows), 'now', o.cur, 'connect_first', o.first)
      order by o.cur desc, o.first desc, o.rk, o.at, coalesce(c.id::text, o.k)), '[]'::jsonb)
    from one o left join public.crm_contacts c on c.id = o.cid where o.cid is null or c.archived_at is null
$$;
create function public.agent_home_profile(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p public.properties;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into p from public.properties where id = p_property;
  if p.id is null or public.property_is_removed(p.id) then raise exception 'Property not found'; end if;
  return jsonb_build_object('id', p.id, 'address', p.address, 'profile_only', p.profile_only, 'stage', p.stage,
    'people', public.property_people_all(p.id),
    'goals', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'became_file_at', l.became_file_at, 'closed_at', l.closed_at, 'closed_reason', l.closed_reason,
        'contact_id', l.contact_id, 'profile_only', p.profile_only, 'property_id', p.id, 'people', public.lead_people_json(l.id),
        'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.lead_id = l.id and t.done_at is null order by t.due_at, t.id limit 1))
        order by (l.status = 'open') desc, l.created_at desc, l.id), '[]'::jsonb) from public.leads l where l.property_id = p.id and l.closed_reason is distinct from 'joined'),
    'interested', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'how', x.role, 'on', x.started_on) order by x.started_on desc nulls last, x.id), '[]'::jsonb)
        from public.crm_property_links x join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null
       where x.property_id = p.id and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing', 'prospective_buyer')));
end $$;

-- ── 4. Properties: every home once, files and the ones from leads ────────────────────────────────────────────────────────────────────
-- A goal closed by joining it to another (097) is left out here and above: the one kept is there.
-- listed: a file, a home with a goal (open or closed) or one someone owns now. A home only looked at by someone is found by searching, so an
-- open home elsewhere never fills the list. find: the address, the lead's words, and each person's names, numbers and emails (099).
create function public.agent_home_cards() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'address', p.address, 'stage', p.stage, 'profile_only', p.profile_only, 'updated_at', p.updated_at, 'people', w.j, 'goals', g.j,
      'listed', not p.profile_only or jsonb_array_length(g.j) > 0 or exists (select 1 from public.crm_property_links x where x.property_id = p.id and x.role = 'owner' and x.is_current),
      'find', lower(concat_ws(' ', p.address, g.t, (select string_agg(coalesce(public.person_find_text((e->>'id')::uuid), e->>'name'), ' ') from jsonb_array_elements(w.j) e)))) order by p.updated_at desc, p.id), '[]'::jsonb)
    from public.properties p
    cross join lateral (select public.property_people_all(p.id) j) w
    cross join lateral (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', l.status, 'place', l.place, 'became_file_at', l.became_file_at, 'contact_id', l.contact_id, 'profile_only', p.profile_only,
          'property_id', p.id, 'people', public.lead_people_json(l.id)) order by (l.status = 'open') desc, l.created_at desc, l.id), '[]'::jsonb) j, string_agg(concat_ws(' ', l.place, l.came_from), ' ') t
        from public.leads l where l.property_id = p.id and l.closed_reason is distinct from 'joined') g
   where not public.property_is_removed(p.id));
end $$;

-- ── 5. Where an old address lands: the record kept, when the one named was joined to another (097; people from 063) ───────────────────
-- p_kind: person, home or goal. The same id when it wasn't joined. Read through to_jsonb, so this also works before 097's column is there.
create function public.agent_profile_kept(p_kind text, p_id uuid) returns uuid language plpgsql stable security definer set search_path = public as $$
declare k uuid := p_id; nx uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind = 'person' then return public.person_kept(p_id); end if;
  if p_kind is null or p_kind not in ('home', 'goal') then raise exception 'A person, a home or a goal'; end if;
  for i in 1 .. 10 loop   -- joined more than once: follow it to the end
    if p_kind = 'home' then select (s.kept->>'joined_to')::uuid into nx from public.record_shelf s where s.kind = 'property' and s.record_id = k and s.state = 'removed';
    else select (to_jsonb(l)->'joined'->>'to')::uuid into nx from public.leads l where l.id = k; end if;
    exit when nx is null or nx = k; k := nx; nx := null;
  end loop;
  return k;
end $$;

-- ── 6. agent_people_cards (099, 101): its goals say why they closed ───────────────────────────────────────────────────────────────────
-- Patched where it stands, so whatever another job last did to that function is kept. Stops if the line isn't there once
do $k$ declare def text; ln text := '''became_file_at'', l.became_file_at, ''contact_id'', l.contact_id,';
begin
  if to_regclass('public.outreach_stops') is null or to_regprocedure('public.lockedon_on(uuid)') is null then raise exception '105: put 103 and 107 live first'; end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception '105: put 099 (the Leads and People tiles) live first'; end if;
  def := pg_get_functiondef('public.agent_people_cards()'::regprocedure);
  if def like '%''closed_reason'', l.closed_reason%' then return; end if;
  if (length(def) - length(replace(def, ln, ''))) <> length(ln) then raise exception '105: agent_people_cards isn''t the shape it was written for'; end if;
  execute replace(def, ln, ln || ' ''closed_reason'', l.closed_reason,');
end $k$;

revoke all on function public.agent_person_reach(uuid), public.agent_profile_kept(text, uuid), public.agent_person_signups(uuid), public.agent_person_lead(uuid, jsonb), public.agent_home_profile(uuid), public.agent_home_cards() from public, anon;
grant execute on function public.agent_person_reach(uuid), public.agent_profile_kept(text, uuid), public.agent_person_signups(uuid), public.agent_person_lead(uuid, jsonb), public.agent_home_profile(uuid), public.agent_home_cards() to authenticated;
revoke all on function public.property_people_all(uuid) from public, anon, authenticated;

-- 106 (holding number: the next free one is taken at go-live). A CIRCLE PICTURE AND A FULL-WIDTH HEADER ON EVERY PERSON AND PROPERTY
-- (Tim, 25 December 2026, 2:38pm: "in the same manner as the appraisal header. Make it image and video compatible").
-- Brief: onboarding/ONE-PROFILE-PLAN.md, part 5. Written ahead of the screens; NOT applied anywhere but a local copy. Goes live with 105.
-- Needs 099 (crm_contacts.card_doc_id, agent_person_card), 082 (property_documents.position) and 097 (double_known) live first.
--
--   property_documents.video_path/_mime/_bytes   a photo that moves: the row is an ordinary photo (the video's still, with its preview), and the
--                              video sits beside it. So order, previews, tiles, lists, joins and Remove all work as for any photo, and whatever
--                              doesn't play videos shows the still. Set once, by agent_photo_video. guard_property_document is not touched.
--   profile-video              private bucket: MP4, WebM or MOV up to 50 MB (as the appraisal's). Tim only; nothing is overwritten or deleted.
--   crm_contacts.picture_look, home_looks.look   what Tim picked: {circle: {...}, header: {...}}, each {doc} or {clip} (the Header
--                              library's, header only) or {none: true}, with where it sits: x, y, zoom, bright. Empty means "Choose for me".
--                              A person's circle is still 099's card_doc_id ("Use as their picture"); picture_look only says where it sits.
--                              A home's sits in a table of its own, which only the functions here can read: a vendor can read the whole row of their
--                              own property, so it can't be a column there.
--   person_card_look           trigger: choosing a person's picture anywhere clears an older "Show none" or position for the circle.
--   person_pics, home_pics     (internal) what shows now. Read only while the picked file is still theirs and not removed; else as if not picked. A
--                              Header library clip already in use carries on if it is archived later, as on an appraisal.
--   agent_profile_pics, agent_profile_picture, agent_profile_circles, agent_photo_video   Tim's.
-- Additive. No row is written when it is applied, and no existing policy or trigger changes. One function changes: 097's double_known gains a line for
-- home_looks, or joining two homes would stop. A pick is never sealed, sent or shown to a client.
-- Undo: the old page first; then drop the triggers guard_photo_video and person_card_look, then the new functions. The columns, home_looks, its line in
-- double_known, the bucket, its policies and its files stay, and this file can be applied again after that.

-- a moment's lock on photos, people and homes: give up after 5 seconds rather than let other work queue behind it
set local lock_timeout = '5s';

-- ── 1. A video beside its photo ──────────────────────────────────────────────────────────────────────────────────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-video', 'profile-video', false, 52428800, array['video/mp4', 'video/webm', 'video/quicktime']) on conflict (id) do nothing;
drop policy if exists profile_video_agent_read on storage.objects;
create policy profile_video_agent_read on storage.objects for select to authenticated using (bucket_id = 'profile-video' and public.is_agent());
drop policy if exists profile_video_agent_add on storage.objects;
create policy profile_video_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'profile-video' and public.is_agent()
  and name ~ '^(people|properties)/[0-9a-f-]{36}/photos/[0-9a-f-]{36}\.(mp4|webm|mov)$');

alter table public.property_documents add column if not exists video_path text, add column if not exists video_mime text, add column if not exists video_bytes bigint;
comment on column public.property_documents.video_path is '106: the video this photo is the still of, in profile-video, under the photo''s own name. Set once (agent_photo_video).';

-- its type and size are read from storage, never taken from the page
create function public.guard_photo_video() returns trigger language plpgsql security definer set search_path = public as $$
declare o record; ext text;
begin
  if tg_op = 'UPDATE' and old.video_path is not null then
    if new.video_path is distinct from old.video_path or new.video_mime is distinct from old.video_mime or new.video_bytes is distinct from old.video_bytes then raise exception 'A video, once filed, never changes. Add a new one instead'; end if;
    return new;
  end if;
  if new.video_path is null then new.video_mime := null; new.video_bytes := null; return new; end if;
  if new.kind is distinct from 'Photo' or new.source <> 'uploaded' or new.bucket <> 'property-files' or new.path !~ '/photos/[^/]+\.jpg$' then raise exception 'A video goes with its own still photo'; end if;
  select x.metadata->>'mimetype' mime, (x.metadata->>'size')::bigint size into o from storage.objects x where x.bucket_id = 'profile-video' and x.name = new.video_path limit 1;
  if o.mime is null then raise exception 'The video hasn''t arrived yet'; end if;
  ext := case o.mime when 'video/mp4' then '.mp4' when 'video/webm' then '.webm' when 'video/quicktime' then '.mov' end;
  if ext is null then raise exception 'Videos must be MP4, WebM or MOV'; end if;
  if new.video_path is distinct from regexp_replace(new.path, '\.jpg$', '') || ext then raise exception 'A video is stored beside its photo'; end if;
  if coalesce(o.size, 0) <= 0 or o.size > 52428800 then raise exception 'Videos can be up to 50 MB'; end if;
  new.video_mime := o.mime; new.video_bytes := o.size;
  return new;
end $$;
create trigger guard_photo_video before insert or update of video_path, video_mime, video_bytes on public.property_documents for each row execute function public.guard_photo_video();

-- file the video of a photo already filed (agent_repo_add or agent_repo_add_person, with the still). Sent twice, it is filed once
create function public.agent_photo_video(p_doc uuid, p_path text) returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.property_documents;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into d from public.property_documents where id = p_doc for no key update;
  if d.id is null or d.archived_at is not null then raise exception 'Picture not found'; end if;
  if nullif(p_path, '') is null then raise exception 'The video hasn''t arrived yet'; end if;
  if d.video_path = p_path then return jsonb_build_object('id', d.id, 'existing', true); end if;
  update public.property_documents set video_path = p_path where id = d.id;
  return jsonb_build_object('id', d.id, 'existing', false);
end $$;

-- ── 2. What Tim picked ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.crm_contacts add column if not exists picture_look jsonb not null default '{}'::jsonb check (jsonb_typeof(picture_look) = 'object');
create table if not exists public.home_looks (
  property_id uuid primary key references public.properties(id),
  look jsonb not null default '{}'::jsonb check (jsonb_typeof(look) = 'object')
);
alter table public.home_looks enable row level security;   -- no policy: only the functions below
revoke all on public.home_looks from public, anon, authenticated;
comment on table public.home_looks is '106: which pictures Tim picked for a home''s circle and header. Only agent_profile_picture writes it. A client never reads it.';
-- 097's list of everything that points at a home: when two homes are joined, the kept home's picks stay and the other's stay on the one that went
do $k$ declare def text; ln text := E'from (values\n    (''home'', ''home_looks.property_id'', ''stays'', ''which pictures head its page; the home kept keeps its own''),';
begin
  if to_regprocedure('public.double_known(text)') is null then raise exception '106: put 097 (Data care) live first, so its joins know about home_looks'; end if;
  def := pg_get_functiondef('public.double_known(text)'::regprocedure);
  if def like '%home_looks.property_id%' then return; end if;
  if (length(def) - length(replace(def, 'from (values', ''))) <> length('from (values') then raise exception '106: double_known isn''t the shape it was written for'; end if;
  execute replace(def, 'from (values', ln);
end $k$;

create function public.person_card_look() returns trigger language plpgsql set search_path = public as $$
begin new.picture_look := new.picture_look - 'circle'; return new; end $$;
create trigger person_card_look before update of card_doc_id on public.crm_contacts for each row when (new.card_doc_id is not null and new.card_doc_id is distinct from old.card_doc_id) execute function public.person_card_look();

-- ── 3. What shows now (internal) ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- one picture, as the page draws it: the file, its preview, its video if it has one, and where it sits. auto: Tim hasn't picked it
create function public.pic_json(p_doc uuid, p_look jsonb, p_auto boolean) returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('doc', d.id, 'path', d.path, 'thumb', d.thumb_path, 'video', d.video_path, 'video_mime', d.video_mime, 'video_bytes', d.video_bytes, 'auto', p_auto))
      || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(p_look) e where e.key in ('x', 'y', 'zoom', 'bright') and not p_auto), '{}'::jsonb)
    from public.property_documents d where d.id = p_doc
$$;
create function public.pic_clip_json(p_clip uuid, p_look jsonb) returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('clip', h.id, 'path', h.path, 'still', h.still_path, 'video_mime', h.mime_type, 'video_bytes', h.size_bytes, 'credit', h.credit, 'auto', false))
      || coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(p_look) e where e.key in ('x', 'y', 'zoom', 'bright')), '{}'::jsonb)
    from public.header_clips h where h.id = p_clip
$$;
-- a photo or screenshot of this home, not removed, with a preview
create function public.home_pic_fits(p_property uuid, p_doc uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.property_documents d where d.id = p_doc and d.property_id = p_property and d.archived_at is null and d.thumb_path is not null and d.source = 'uploaded'
    and d.kind in ('Photo', 'Post or listing screenshot'))
$$;
-- circle: the one picked; else the picture picked for its open goal's card (063); else its first photo, in the home's one order (082), or the newest when it has none.
-- header: the one picked; else the first photo that isn't in the circle; else the photo that is. A screenshot is only a header if picked.
create function public.home_pics(p_property uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare k jsonb; c jsonb; h jsonb; pics uuid[]; cd uuid; ca boolean := true; cj jsonb; hj jsonb; hd uuid; ord boolean;
begin
  k := coalesce((select x.look from public.home_looks x where x.property_id = p_property), '{}'::jsonb);
  if not exists (select 1 from public.properties p where p.id = p_property) then return jsonb_build_object('circle', null, 'header', null); end if;
  c := coalesce(k->'circle', '{}'::jsonb); h := coalesce(k->'header', '{}'::jsonb);
  -- a home he has put in order (082): that order. One he hasn't: the newest first, as its tile has always shown
  ord := exists (select 1 from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source <> 'generated' and d.archived_at is null and d.position is not null);
  pics := array(select d.id from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source = 'uploaded' and d.archived_at is null and d.thumb_path is not null
    order by d.position nulls last, case when ord then coalesce(d.taken_at, d.created_at) end, case when not ord then d.created_at end desc, d.created_at, d.id);
  if c ? 'doc' and public.home_pic_fits(p_property, (c->>'doc')::uuid) then cd := (c->>'doc')::uuid; ca := false;
  elsif not c ? 'none' then
    select public.lead_card_doc(l.id) into cd from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.status = 'open' and public.lead_card_doc(l.id) is not null order by l.created_at desc, l.id limit 1;
    cd := coalesce(cd, pics[1]);
  end if;
  if cd is not null then cj := public.pic_json(cd, c, ca); end if;
  if h ? 'doc' and public.home_pic_fits(p_property, (h->>'doc')::uuid) then hj := public.pic_json((h->>'doc')::uuid, h, false);
  elsif h ? 'clip' then hj := public.pic_clip_json((h->>'clip')::uuid, h);
  end if;
  if hj is null and not h ? 'none' then
    select u.id into hd from unnest(pics) with ordinality u(id, n) where u.id is distinct from cd order by u.n limit 1;
    hd := coalesce(hd, pics[1]);
    if hd is not null then hj := public.pic_json(hd, '{}'::jsonb, true); end if;
  end if;
  return jsonb_build_object('circle', cj, 'header', hj);
end $$;
-- the homes a person's header may come from: the one they're selling first (their open goal), then ones they own now; never one in Removed
create function public.person_pic_homes(p_contact uuid) returns uuid[] language sql stable set search_path = public as $$
  select coalesce(array_agg(z.pid order by z.r, z.at desc, z.pid), '{}'::uuid[]) from (select y.pid, min(y.r) r, max(y.at) at from (
      select l.property_id pid, 1 r, l.created_at at from public.leads l where l.kind = 'seller' and l.status = 'open' and l.property_id is not null
        and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = p_contact and x.part in ('owner', 'co_owner'))
      union all select x.property_id, 2, x.created_at from public.crm_property_links x where x.contact_id = p_contact and x.role = 'owner' and x.is_current) y
    where not public.property_is_removed(y.pid) group by y.pid) z
$$;
create function public.person_circle(p_contact uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare c jsonb; d uuid;
begin
  select coalesce(x.picture_look->'circle', '{}'::jsonb) into c from public.crm_contacts x where x.id = p_contact;
  d := public.person_card_doc(p_contact);   -- 099
  if d is not null then return public.pic_json(d, case when c->>'doc' = d::text then c else '{}'::jsonb end, false); end if;
  if c ? 'none' then return null; end if;
  select x.id into d from public.property_documents x where x.contact_id = p_contact and x.kind = 'Photo' and x.archived_at is null and x.thumb_path is not null order by x.created_at desc, x.id limit 1;
  return case when d is not null then public.pic_json(d, '{}'::jsonb, true) end;
end $$;
-- header: the one picked (a file of theirs, a photo of a home of theirs, or a clip); else their home's header, marked with that home
create function public.person_pics(p_contact uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare h jsonb; hj jsonb; homes uuid[] := public.person_pic_homes(p_contact); pid uuid;
begin
  select coalesce(x.picture_look->'header', '{}'::jsonb) into h from public.crm_contacts x where x.id = p_contact;
  if h ? 'doc' and (public.person_card_fits(p_contact, (h->>'doc')::uuid) or exists (select 1 from unnest(homes) u where public.home_pic_fits(u, (h->>'doc')::uuid))) then hj := public.pic_json((h->>'doc')::uuid, h, false);
  elsif h ? 'clip' then hj := public.pic_clip_json((h->>'clip')::uuid, h);
  end if;
  if hj is null and not h ? 'none' then
    foreach pid in array homes loop
      hj := public.home_pics(pid)->'header';
      if jsonb_typeof(hj) = 'object' then hj := hj || jsonb_build_object('auto', true, 'home', pid); exit; end if;
      hj := null;
    end loop;
  end if;
  return jsonb_build_object('circle', public.person_circle(p_contact), 'header', hj);
end $$;

-- ── 4. Tim's ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- one profile's two pictures, and what he picked. Exactly one of the two ids
create function public.agent_profile_pics(p_contact uuid, p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if (p_contact is null) = (p_property is null) then raise exception 'One person or one property'; end if;
  if p_contact is not null then
    if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
    return public.person_pics(p_contact) || jsonb_build_object('homes', to_jsonb(public.person_pic_homes(p_contact)), 'none', (select jsonb_build_object('circle', coalesce(c.picture_look->'circle' ? 'none', false), 'header', coalesce(c.picture_look->'header' ? 'none', false)) from public.crm_contacts c where c.id = p_contact));
  end if;
  if not exists (select 1 from public.properties where id = p_property) or public.property_is_removed(p_property) then raise exception 'Property not found'; end if;
  return public.home_pics(p_property) || jsonb_build_object('none', (select jsonb_build_object('circle', coalesce(k->'circle' ? 'none', false), 'header', coalesce(k->'header' ? 'none', false)) from (select (select x.look from public.home_looks x where x.property_id = p_property) k) z));
end $$;

-- pick one. p: {} or null, "Choose for me"; { none: true }; { doc, x, y, zoom, bright }; { clip, x, y, zoom, bright } (header only)
create function public.agent_profile_picture(p_contact uuid, p_property uuid, p_slot text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb := '{}'::jsonb; d uuid; cl uuid; k text; n numeric; lo numeric; hi numeric; cd uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if (p_contact is null) = (p_property is null) then raise exception 'One person or one property'; end if;
  if p_slot is null or p_slot not in ('circle', 'header') then raise exception 'The circle or the header'; end if;
  p := coalesce(p, '{}'::jsonb);
  if jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  begin d := nullif(p->>'doc', '')::uuid; cl := nullif(p->>'clip', '')::uuid; exception when others then raise exception 'Picture not found'; end;
  if d is not null and cl is not null then raise exception 'Pick one picture'; end if;
  if cl is not null and p_slot = 'circle' then raise exception 'A Header library clip goes in the header'; end if;
  -- the row first, so what is checked is what is saved
  if p_contact is not null then
    perform public.contact_take(p_contact, false);
    select x.card_doc_id into cd from public.crm_contacts x where x.id = p_contact and x.archived_at is null;
    if not found then raise exception 'Person not found'; end if;
  else
    perform 1 from public.properties x where x.id = p_property for no key update;
    if not found or public.property_is_removed(p_property) then raise exception 'Property not found'; end if;
  end if;
  if d is not null then
    if p_contact is null then
      if not public.home_pic_fits(p_property, d) then raise exception 'That picture is not one of this home''s'; end if;
    elsif not (public.person_card_fits(p_contact, d) or (p_slot = 'header' and exists (select 1 from unnest(public.person_pic_homes(p_contact)) u where public.home_pic_fits(u, d)))) then
      raise exception 'That picture is not filed with them';
    end if;
    v := jsonb_build_object('doc', d);
  elsif cl is not null then
    if not exists (select 1 from public.header_clips h where h.id = cl and h.archived_at is null) then raise exception 'That clip is not in the Header library now'; end if;
    v := jsonb_build_object('clip', cl);
  elsif p->'none' = 'true'::jsonb then v := '{"none": true}'::jsonb;
  end if;
  if d is not null or cl is not null then
    foreach k in array array['x', 'y', 'zoom', 'bright'] loop
      if jsonb_typeof(p->k) = 'number' then
        n := (p->>k)::numeric; lo := case k when 'zoom' then 1 when 'bright' then 0.5 else 0 end; hi := case k when 'zoom' then 3 when 'bright' then 1.5 else 100 end;
        if n < lo or n > hi then raise exception 'That is further than the picture can move'; end if;
        v := v || jsonb_build_object(k, round(n, 2));
      end if;
    end loop;
  end if;
  if p_contact is not null then
    if p_slot = 'circle' and cd is distinct from d then perform public.agent_person_card(p_contact, d); end if;   -- 099: their picture everywhere, kept in their changes with Undo
    update public.crm_contacts c set picture_look = case when v = '{}'::jsonb then c.picture_look - p_slot else c.picture_look || jsonb_build_object(p_slot, v) end
     where c.id = p_contact and coalesce(c.picture_look->p_slot, '{}'::jsonb) is distinct from v;
    return public.person_pics(p_contact);
  end if;
  -- "Choose for me" where nothing was ever picked keeps nothing: no empty row for 107's Undo to take for something added since
  if v = '{}'::jsonb and not exists (select 1 from public.home_looks x where x.property_id = p_property) then return public.home_pics(p_property); end if;
  insert into public.home_looks as x (property_id, look) values (p_property, case when v = '{}'::jsonb then v else jsonb_build_object(p_slot, v) end)
    on conflict (property_id) do update set look = case when v = '{}'::jsonb then x.look - p_slot else x.look || jsonb_build_object(p_slot, v) end where coalesce(x.look->p_slot, '{}'::jsonb) is distinct from v;
  return public.home_pics(p_property);
end $$;

-- every circle at once, for the tiles on Leads, People and Properties: only those with one, by id
create function public.agent_profile_circles() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'people', (select coalesce(jsonb_object_agg(q.id, q.j), '{}'::jsonb) from (select c.id, public.person_circle(c.id) j from public.crm_contacts c
        where c.archived_at is null and exists (select 1 from public.property_documents d where d.contact_id = c.id and d.archived_at is null)) q where q.j is not null),
    'homes', (select coalesce(jsonb_object_agg(q.id, q.j), '{}'::jsonb) from (select p.id, nullif(public.home_pics(p.id)->'circle', 'null'::jsonb) j from public.properties p
        where not public.property_is_removed(p.id) and exists (select 1 from public.property_documents d where d.property_id = p.id and d.archived_at is null)) q where q.j is not null));
end $$;

revoke all on function public.guard_photo_video(), public.person_card_look(), public.pic_json(uuid, jsonb, boolean), public.pic_clip_json(uuid, jsonb), public.home_pic_fits(uuid, uuid), public.home_pics(uuid), public.person_pic_homes(uuid),
  public.person_circle(uuid), public.person_pics(uuid) from public, anon, authenticated;
revoke all on function public.agent_photo_video(uuid, text), public.agent_profile_pics(uuid, uuid), public.agent_profile_picture(uuid, uuid, text, jsonb), public.agent_profile_circles() from public, anon;
grant execute on function public.agent_photo_video(uuid, text), public.agent_profile_pics(uuid, uuid), public.agent_profile_picture(uuid, uuid, text, jsonb), public.agent_profile_circles() to authenticated;
$mig$;
  after0 := jsonb_build_object('contacts', (select md5(coalesce(string_agg((to_jsonb(c) - 'picture_look')::text, ',' order by c.id), '')) from public.crm_contacts c), 'homes', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.properties c),
    'docs', (select md5(coalesce(string_agg((to_jsonb(c) - 'video_path' - 'video_mime' - 'video_bytes')::text, ',' order by c.id), '')) from public.property_documents c), 'leads', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.leads c),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.oid <= x::oid and p.proname not in ('double_known', 'agent_people_cards')),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal and t.tgname not in ('guard_photo_video', 'person_card_look')));
  n := n + 1; if base <> after0 then bad := bad || 'applying it changed something already there: ' || (select string_agg(e.key, ' ') from jsonb_each(base) e where after0->e.key <> e.value) || '; '; end if;
  -- who may call what
  n := n + 1; select string_agg(p.proname, ' ') into x from pg_proc p where p.oid in ('public.property_people_all(uuid)'::regprocedure, 'public.home_pics(uuid)'::regprocedure, 'public.person_pics(uuid)'::regprocedure, 'public.person_circle(uuid)'::regprocedure, 'public.person_pic_homes(uuid)'::regprocedure,
      'public.home_pic_fits(uuid,uuid)'::regprocedure, 'public.pic_json(uuid,jsonb,boolean)'::regprocedure, 'public.pic_clip_json(uuid,jsonb)'::regprocedure, 'public.guard_photo_video()'::regprocedure, 'public.person_card_look()'::regprocedure) and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'));
  if x is not null then bad := bad || 'open to be called: ' || x || '; '; end if;
  n := n + 1; select string_agg(p.proname, ' ') into x from pg_proc p where p.proname in ('agent_person_reach', 'agent_person_signups', 'agent_person_lead', 'agent_home_profile', 'agent_home_cards', 'agent_photo_video', 'agent_profile_pics', 'agent_profile_picture', 'agent_profile_circles', 'agent_profile_kept') and (has_function_privilege('anon', p.oid, 'execute') or not has_function_privilege('authenticated', p.oid, 'execute'));
  if x is not null then bad := bad || 'grants: ' || x || '; '; end if;
  perform set_config('request.jwt.claims', stranger, true);
  for js in select unnest(array['select public.agent_person_signups(gen_random_uuid())', 'select public.agent_person_lead(gen_random_uuid())', 'select public.agent_home_profile(gen_random_uuid())', 'select public.agent_home_cards()', 'select public.agent_photo_video(gen_random_uuid(), ''x'')',
      'select public.agent_profile_pics(gen_random_uuid(), null)', 'select public.agent_profile_picture(gen_random_uuid(), null, ''circle'', ''{}'')', 'select public.agent_profile_circles()', 'select public.agent_profile_kept(''home'', gen_random_uuid())']) loop
    n := n + 1; begin execute js; bad := bad || 'a stranger could: ' || js || '; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || js || ' said ' || sqlerrm || '; '; end if; end;
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  -- the people cards' goals say why they closed, once, and nothing else about that function moved
  n := n + 1; select pg_get_functiondef('public.agent_people_cards()'::regprocedure) into x;
  if (length(x) - length(replace(x, '''closed_reason'', l.closed_reason,', ''))) <> length('''closed_reason'', l.closed_reason,') then bad := bad || 'closed_reason on the people cards; '; end if;
  -- what 097 must know about: every new pointer at a person, home or goal is on its list
  if to_regprocedure('public.double_known(text)') is not null then
    n := n + 1; select string_agg(c.relname || '.' || a.attname, ' ') into x from pg_constraint q join pg_class c on c.oid = q.conrelid join pg_attribute a on a.attrelid = c.oid and a.attnum = any (q.conkey) where q.contype = 'f' and c.relname in ('home_looks', 'crm_contacts', 'property_documents')
      and q.confrelid = 'public.properties'::regclass and not exists (select 1 from public.double_known('home') z where z.col = c.relname || '.' || a.attname);
    if x is not null then bad := bad || 'double_known doesn''t know ' || x || '; '; end if;
  end if;
  -- the video bucket: private, videos only, Tim only
  if exists (select 1 from storage.buckets) then n := n + 1; if (select public or file_size_limit <> 52428800 or allowed_mime_types <> array['video/mp4', 'video/webm', 'video/quicktime'] from storage.buckets where id = 'profile-video') then bad := bad || 'the video bucket; '; end if; end if;
  if not (select relrowsecurity from pg_class where oid = 'storage.objects'::regclass) then execute 'alter table storage.objects enable row level security'; execute 'grant usage on schema storage to authenticated'; execute 'grant select, insert on storage.objects to authenticated'; end if;
  x := 'people/' || gen_random_uuid() || '/photos/' || gen_random_uuid() || '.mp4';
  foreach js in array array[agent, stranger] loop
    perform set_config('request.jwt.claims', js, true); set local role authenticated; n := n + 3;
    begin insert into storage.objects (bucket_id, name, metadata) values ('profile-video', case when js = agent then x else replace(x, 'people', 'properties') end, '{"mimetype":"video/mp4","size":5}'); if js = stranger then bad := bad || 'a stranger filed a video; '; end if;
    exception when others then if js = agent then bad := bad || 'Tim can''t file a video: ' || sqlerrm || '; '; end if; end;
    begin insert into storage.objects (bucket_id, name, metadata) values ('profile-video', 'elsewhere/' || x, '{"mimetype":"video/mp4","size":5}'); bad := bad || 'a video filed anywhere; '; exception when others then null; end;
    if (select count(*) from storage.objects where bucket_id = 'profile-video') <> (case when js = agent then 1 else 0 end) then bad := bad || 'who sees videos; '; end if;
    begin perform 1 from public.home_looks; bad := bad || 'home_looks can be read; '; exception when insufficient_privilege then null; end;
    reset role;
  end loop;
  perform set_config('request.jwt.claims', agent, true);

  -- ── the people and homes: Mere and Sam own 1; Mere also buys; Ana owns a home with only a description ──
  r := public.agent_lead_create('{"kind":"seller","address":"1 Rbop Street, Kenmure, Dunedin","name":"Mere Rbop","phone":"021 000 7001"}'); l1 := (r->>'id')::uuid; mere := (r->'person'->>'contact_id')::uuid;
  select property_id into p1 from public.leads where id = l1;
  sam := (public.agent_lead_people_add(l1, '{"name":"Sam Rbop","phone":"021 000 7002","part":"owner"}')->>'contact_id')::uuid;
  l2 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mornington', 'contact_id', mere))->>'id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","place":"Rbop villa by the park","name":"Ana Rbop"}'); l3 := (r->>'id')::uuid; ana := (r->'person'->>'contact_id')::uuid;
  select property_id into p2 from public.leads where id = l3;

  -- ── 105: sign-ups go with the person who made them ──
  insert into public.report_signups (token_hash, first_name, last_name, email, mobile, mobile_norm, consent, via, net_hash, contact_id, lead_id, way_in) values (md5('rbop1') || md5('a'), 'Mere', 'Rbop', 'mere.rbop@example.com', '021 000 7001', '0210007001', false, 'online', repeat('c', 64), mere, l1, 'texts_page') returning id into s1;
  insert into public.report_signups (token_hash, first_name, last_name, email, mobile, mobile_norm, consent, via, net_hash, contact_id, lead_id, way_in) values (md5('rbop2') || md5('b'), 'Sam', 'Rbop', 'sam.rbop@example.com', '021 000 7002', '0210007002', false, 'online', repeat('d', 64), sam, l1, 'texts_page') returning id into s2;
  r := public.agent_person_signups(mere); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s1::text or r->0->>'lead_id' <> l1::text then bad := bad || 'Mere''s sign-ups ' || r::text || '; '; end if;
  r := public.agent_person_signups(sam); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s2::text then bad := bad || 'Sam''s sign-ups; '; end if;
  n := n + 1; if public.agent_person_signups(ana) <> '[]'::jsonb then bad := bad || 'Ana has sign-ups; '; end if;
  -- a sign-up that still names a record joined to someone is that someone's
  insert into public.crm_contacts (display_name, relationship) values ('Rbop Old', 'lead') returning id into dup;
  update public.report_signups set contact_id = dup where id = s1; update public.crm_contacts set archived_at = now(), custom = jsonb_build_object('joined_to', mere) where id = dup;
  r := public.agent_person_signups(mere); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s1::text then bad := bad || 'a joined record''s sign-up is lost; '; end if;
  n := n + 1; begin perform public.agent_person_signups(dup); bad := bad || 'an archived person opened; '; exception when others then null; end;

  -- ── 105: "I've connected", and back ──
  set constraints all immediate;
  insert into public.crm_tasks (title, due_at, lead_id, contact_id, source) values ('Rbop reminder', now() + interval '3 days', l1, mere, 'report_trail:7') returning id into t1;
  insert into public.crm_tasks (title, due_at, done_at, lead_id, contact_id, source) values ('Rbop reminder done before', now() - interval '3 days', now() - interval '2 days', l1, mere, 'report_trail:1') returning id into t2;
  update public.crm_contacts set temperature = 'warming' where id = mere;
  perform public.agent_person_connect(mere);
  n := n + 1; if (select relationship from public.crm_contacts where id = mere) = 'lead' or (select done_at from public.crm_tasks where id = t1) is null then bad := bad || 'connecting didn''t (the test''s own footing); '; end if;
  r := public.agent_person_lead(mere, '{"temperature":"warming"}');
  n := n + 1; if (select (relationship, temperature, contact_since is null)::text from public.crm_contacts where id = mere) <> '(lead,warming,t)' or r->>'undone' <> 'true' then bad := bad || 'undo left them ' || (select to_jsonb(c)::text from public.crm_contacts c where id = mere) || '; '; end if;
  n := n + 1; if (select connected_at from public.leads where id = l1) is not null or (select connected_at from public.leads where id = l2) is not null then bad := bad || 'a goal still says connected; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t1) is not null then bad := bad || 'the reminder didn''t come back; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t2) is null then bad := bad || 'a reminder done earlier came back; '; end if;
  n := n + 1; r := public.agent_person_lead(mere); if r->>'again' <> 'true' then bad := bad || 'a second tap: ' || r::text || '; '; end if;
  n := n + 1; if (select relationship from public.crm_contacts where id = sam) <> 'lead' then bad := bad || 'Sam changed with Mere; '; end if;
  -- a contact of old, tagged by Tim himself: the day they became one stays
  perform public.agent_person_connect(sam); update public.crm_contacts set contact_since = now() - interval '40 days' where id = sam;
  r := public.agent_person_lead(sam); n := n + 1; if r->>'undone' <> 'false' or (select contact_since from public.crm_contacts where id = sam) is null then bad := bad || 'an old contact lost the day; '; end if;
  -- ... and connected again, the reminder open when he tapped comes back though they were a contact long before; one that wasn't named doesn't
  insert into public.crm_tasks (title, due_at, lead_id, contact_id, source) values ('Rbop reminder two', now() + interval '3 days', l3, ana, 'report_trail:30') returning id into t3;
  update public.crm_contacts set relationship = 'contact', contact_since = now() - interval '40 days' where id = ana; perform public.agent_person_lead(ana);
  perform public.agent_person_connect(ana); r := public.agent_person_lead(ana, '{}'); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'a reminder nobody named came back; '; end if;
  perform public.agent_person_connect(ana); r := public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3, t2)));
  n := n + 1; if (select done_at from public.crm_tasks where id = t3) is not null or (select contact_since from public.crm_contacts where id = ana) is null then bad := bad || 'an old contact''s reminder didn''t come back; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t2) is null then bad := bad || 'someone else''s reminder came back; '; end if;
  -- two named on one goal: the later one only
  update public.crm_tasks set done_at = now() - interval '1 hour' where id = t3; insert into public.crm_tasks (title, due_at, done_at, lead_id, contact_id, source) values ('Rbop reminder three', now(), now() - interval '2 hours', l3, ana, 'report_trail:7') returning id into f;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3, f))); n := n + 1; if (select string_agg(title, ',') from public.crm_tasks where lead_id = l3 and done_at is null) is distinct from 'Rbop reminder two' then bad := bad || 'two named reminders; '; end if;
  -- never while another step is open on that goal, and never one done days ago
  update public.crm_tasks set done_at = now() where id = t3; insert into public.crm_tasks (title, due_at, lead_id, contact_id) values ('Rbop own step', now() + interval '1 day', l3, ana) returning id into f;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3))); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'two next steps on one goal; '; end if;
  update public.crm_tasks set done_at = now() where id = f; update public.crm_tasks set done_at = now() - interval '3 days' where id = t3;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3))); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'an old reminder came back; '; end if;
  -- who can't be
  if exists (select 1 from public.agreements) or to_regclass('public.agreements') is not null then
    begin   -- on an agreement: the row goes with this inner block
      insert into public.agreements (property_id) values (p1) returning id into f; insert into public.agreement_people (agreement_id, contact_id, legal_name, position) values (f, sam, 'Sam Rbop', 1); update public.agreement_people set contact_id = sam where agreement_id = f;
      begin perform public.agent_person_lead(sam); x := 'tagged'; exception when others then x := sqlerrm; end; raise exception 'undo %', x;
    exception when others then n := n + 1; if sqlerrm <> 'undo They are on an agreement, so they stay a contact' then bad := bad || 'someone on an agreement: ' || sqlerrm || '; '; end if; end;
  end if;
  foreach x in array array['customer', 'client'] loop
    update public.crm_contacts set relationship = x where id = sam; n := n + 1;
    begin perform public.agent_person_lead(sam); bad := bad || 'a ' || x || ' became a lead; '; exception when others then if sqlerrm not like 'They are a ' || x || '%' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  insert into public.crm_contacts (display_name, relationship) values ('Rbop Nogoal', 'contact') returning id into kept;
  n := n + 1; begin perform public.agent_person_lead(kept); bad := bad || 'tagged with no goal; '; exception when others then if sqlerrm <> 'Add a goal for them first' then bad := bad || sqlerrm || '; '; end if; end;
  update public.crm_contacts set relationship = 'contact' where id = sam;
  n := n + 1; begin perform public.agent_person_lead(sam, '{"temperature":"boiling"}'); bad := bad || 'any warmth goes; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_person_lead(dup); bad := bad || 'an archived person tagged; '; exception when others then null; end;

  -- ── 105: a home's profile ──
  insert into public.crm_property_links (contact_id, property_id, role) values (kept, p1, 'open_home_attendee');
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (ana, p1, 'enquirer', false);   -- asked once, not now
  insert into public.property_people (property_id, legal_name, position) values (p1, 'Zed Rbop Norecord', 9); update public.property_people set contact_id = null where property_id = p1 and legal_name = 'Zed Rbop Norecord'; delete from public.crm_property_links where property_id = p1 and contact_id in (select id from public.crm_contacts where display_name = 'Zed Rbop Norecord' or legal_name = 'Zed Rbop Norecord');
  r := public.agent_home_profile(p1);
  n := n + 1; if (select string_agg(e->>'name', ',') from jsonb_array_elements(r->'people') e) <> 'Mere Rbop,Zed Rbop Norecord,Sam Rbop' or not (r->'people'->0->>'connect_first')::boolean then bad := bad || 'who is on it: ' || (r->'people')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(r->'goals') <> 1 or r->'goals'->0->>'id' <> l1::text or jsonb_array_length(r->'interested') <> 1 or r->'interested'->0->>'name' <> 'Rbop Nogoal' then bad := bad || 'its goals or who asked: ' || r::text || '; '; end if;
  -- an owner who has gone shows last, and not as here now; a name on a file with no record still shows
  update public.crm_property_links set is_current = false where contact_id = sam and property_id = p1; delete from public.lead_people where lead_id = l1 and contact_id = sam;
  insert into public.crm_property_links (contact_id, property_id, role, is_current) select sam, p1, 'owner', false where not exists (select 1 from public.crm_property_links where contact_id = sam and property_id = p1 and role = 'owner');
  r := public.agent_home_profile(p1); n := n + 1; if r->'people'->2->>'name' <> 'Sam Rbop' or (r->'people'->2->>'now')::boolean then bad := bad || 'a past owner: ' || (r->'people')::text || '; '; end if;
  -- the list
  r := public.agent_home_cards();
  select e into r2 from jsonb_array_elements(r) e where e->>'id' = p1::text;
  n := n + 1; if not (r2->>'listed')::boolean or r2->>'find' not like '%mere rbop%' or r2->>'find' not like '%0210007001%' or r2->>'find' not like '%1 rbop street%' then bad := bad || 'finding a home: ' || coalesce(r2->>'find', 'none') || '; '; end if;
  select e into r2 from jsonb_array_elements(r) e where e->>'id' = p2::text; n := n + 1; if r2->>'find' not like '%rbop villa by the park%' or not (r2->>'listed')::boolean then bad := bad || 'a home with only a description; '; end if;
  perform set_config('app.lead_make', 'on', true);   insert into public.properties (address, profile_only) values ('9 Rbop Lookedat Road, Dunedin', true) returning id into pf; insert into public.crm_property_links (contact_id, property_id, role) values (kept, pf, 'open_home_attendee');
  select e into r2 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = pf::text; n := n + 1; if (r2->>'listed')::boolean then bad := bad || 'a home only looked at fills the list; '; end if;
  -- a home someone used to own isn't one of his to work on
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (kept, pf, 'owner', false); select e into r2 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = pf::text; n := n + 1; if (r2->>'listed')::boolean then bad := bad || 'a past owner lists a home; '; end if;
  -- joined records (097): a goal joined to another is on no list, and an old address finds the one kept, twice joined too
  if exists (select 1 from pg_attribute where attrelid = 'public.leads'::regclass and attname = 'joined' and not attisdropped) then
    insert into public.leads (kind, status, property_id, contact_id, closed_at, closed_reason) values ('seller', 'closed', p1, mere, now(), 'joined') returning id into f; execute 'update public.leads set joined = jsonb_build_object(''to'', $1) where id = $2' using l1, f;
    insert into public.leads (kind, status, property_id, contact_id, closed_at, closed_reason) values ('seller', 'closed', p1, mere, now(), 'joined') returning id into dd; execute 'update public.leads set joined = jsonb_build_object(''to'', $1) where id = $2' using f, dd;
    n := n + 2; if public.agent_profile_kept('goal', dd) <> l1 or public.agent_profile_kept('goal', l1) <> l1 then bad := bad || 'a joined goal''s address; '; end if;
    if jsonb_array_length(public.agent_home_profile(p1)->'goals') <> 1 or exists (select 1 from jsonb_array_elements(public.agent_home_cards()) e, jsonb_array_elements(e->'goals') g where g->>'id' in (f::text, dd::text)) then bad := bad || 'a joined goal is listed; '; end if;
  end if;
  n := n + 2; if public.agent_profile_kept('person', dup) <> mere or public.agent_profile_kept('home', p1) <> p1 then bad := bad || 'a joined person''s address; '; end if;
  begin perform public.agent_profile_kept('cat', p1); bad := bad || 'kept, of anything; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_home_profile(gen_random_uuid()); bad := bad || 'no such home opened; '; exception when others then null; end;

  -- ── the quick buttons: never for someone who said no ──
  r := public.agent_person_reach(mere); n := n + 1; if r <> '{"ok":true,"email":true,"text_no":[]}'::jsonb then bad := bad || 'reach, nothing said: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'opted_out' where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or r->>'email' <> 'false' then bad := bad || 'reach, a no to emails: ' || r::text || '; '; end if;
  update public.crm_contacts set status = 'do_not_contact' where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' or r->>'email' <> 'false' then bad := bad || 'reach, do not contact: ' || r::text || '; '; end if;
  n := n + 1; begin perform public.agent_person_lead(mere, '{}'); bad := bad || 'someone marked do not contact put back on Leads; '; exception when others then if sqlerrm not like 'They are marked do not contact%' then bad := bad || 'in other words: ' || sqlerrm || '; '; end if; end;
  update public.crm_contacts set status = 'active', marketing_consent = 'unknown' where id = mere;
  dd := public.outreach_stop_put('Rbop Someone', array['Rbop Someone'], '1 Rbop Way', null, mere, null, 'Asked at the door', current_date);
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, a stop from Prospecting: ' || r::text || '; '; end if;
  perform public.outreach_stop_lift(array[dd]); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, the stop lifted: ' || r::text || '; '; end if;
  -- DNC put on by hand and taken off (107): nothing while it is on; off, the buttons are back though their letters stay stopped. The same mark on another
  -- name of theirs still counts
  perform public.agent_contact_dnc(mere, true); perform public.agent_outreach_sweep(); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, marked DNC: ' || r::text || '; '; end if;
  perform public.agent_contact_dnc(mere, false); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or not exists (select 1 from public.outreach_stops s where s.contact_id = mere and s.kind = 'status' and s.lifted_at is null) then bad := bad || 'reach, DNC off, letters still stopped: ' || r::text || '; '; end if;
  update public.outreach_stops set why = 'The same person as Rbop Other, who is marked do not contact in People' where contact_id = mere and kind = 'status'; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, marked under another name: ' || r::text || '; '; end if;
  update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null; update public.crm_contacts set marketing_consent = 'unknown' where id = mere;
  -- his Undo of taking it off puts back their no, not the mark: still hidden, till he marks them and takes it off again
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You took %' order by h.at desc limit 1)); update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null;
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' or (select marketing_consent from public.crm_contacts where id = mere) <> 'opted_out' then bad := bad || 'reach, taking it off undone: ' || r::text || '; '; end if;
  perform public.agent_contact_dnc(mere, true); perform public.agent_contact_dnc(mere, false); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, marked and taken off after that: ' || r::text || '; '; end if;
  -- the same, with their own no there first; then a yes brings the buttons back, and a later no to emails alone leaves them
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere; perform public.agent_contact_dnc(mere, true); perform public.agent_contact_dnc(mere, false);
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You took %' order by h.at desc limit 1)); update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null;
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, undone with their own no: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'They rang', consent_at = now() where id = mere; perform public.contact_change_put(mere, 'consent', null, 'Said yes', '{"state":"opted_out"}', '{"state":"opted_in"}');
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere; perform public.contact_change_put(mere, 'consent', null, 'Said no', '{"state":"opted_in"}', '{"state":"opted_out"}');
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or r->>'email' <> 'false' then bad := bad || 'reach, a yes and then a no to emails: ' || r::text || '; '; end if;
  -- LockedOn's question answered "not them", and that undone: hidden, by the source of the no
  update public.crm_contacts set consent_source = public.lockedon_why(true) where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, a no of the mark''s come back: ' || r::text || '; '; end if;
  -- the whole way round, with their own no there first: asked, "not them", undone
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere;
  perform public.lockedon_close(mere, array(select (case when m.kind = 'email' then 'email|' else 'phone|' end) || m.value_norm from public.crm_contact_methods m where m.contact_id = mere and m.value_norm is not null)); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, asked about: ' || r::text || '; '; end if;
  perform public.agent_lockedon_settle((select g.id from public.lockedon_records g where g.kind = 'mark' and g.lockedon_id = mere::text), '{"same": false}'); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, not them: ' || r::text || '; '; end if;
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You said they are not%' order by h.at desc limit 1)); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, not them, undone: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'unknown', consent_source = null, consent_at = null where id = mere;
  -- a mark from before 107, with nothing behind it, wiped by archiving: their stop still says so
  insert into public.crm_contacts (display_name, status) values ('Rbop Older', 'do_not_contact') returning id into dd; perform public.agent_outreach_sweep(); perform public.agent_person_archive(dd); perform public.agent_person_restore(dd);
  r := public.agent_person_reach(dd); n := n + 1; if r->>'ok' <> 'false' or (select status from public.crm_contacts where id = dd) <> 'active' then bad := bad || 'reach, an old mark wiped by archiving: ' || r::text || '; '; end if;
  update public.outreach_stops set lifted_at = now() where contact_id = dd and lifted_at is null; r := public.agent_person_reach(dd); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, and its letters let go: ' || r::text || '; '; end if;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (mere, 'mobile', '021 000 7788', 'tim') returning id into dd;
  perform public.text_stop_number(public.report_text_e164('021 000 7788'), 'tim', 'STOP'); r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> jsonb_build_array(dd) or r->>'ok' <> 'true' then bad := bad || 'reach, a number that asked the texts to stop: ' || r::text || '; '; end if;
  -- written a way that can't be checked against the stops: no Text to it, but only for a mobile
  update public.crm_contact_methods set value = '64 21 000 7799' where id = dd; r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> jsonb_build_array(dd) then bad := bad || 'reach, a mobile that can''t be checked: ' || r::text || '; '; end if;
  update public.crm_contact_methods set value = '+64 21 000 7799' where id = dd; r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> '[]'::jsonb then bad := bad || 'reach, a mobile written another way: ' || r::text || '; '; end if;

  -- ── 106: pictures ──
  n := n + 1; if public.agent_profile_pics(null, p1) - 'none' <> '{"circle":null,"header":null}'::jsonb or public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb then bad := bad || 'a picture from nowhere: ' || public.agent_profile_pics(mere, null)::text || '; '; end if;
  -- three photos on the home, one of Mere, one on Ana's home, one on the looked-at home
  for i in 1 .. 6 loop
    x := case when i <= 3 then 'properties/' || p1 when i = 4 then 'people/' || mere when i = 5 then 'properties/' || p2 else 'properties/' || pf end || '/photos/' || k[i];
    insert into storage.objects (bucket_id, name, metadata) values ('property-files', x || '.jpg', '{"mimetype":"image/jpeg","size":2048}'), ('property-files', x || '.thumb.jpg', '{"mimetype":"image/jpeg","size":200}');
    r := jsonb_build_object('key', k[i], 'kind', 'Photo', 'name', i || '.jpg', 'path', x || '.jpg', 'thumb_path', x || '.thumb.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha, 'taken_at', '2026-01-0' || i || 'T10:00:00Z');
    d := d || ((case when i = 4 then public.agent_repo_add_person(mere, r) else public.agent_repo_add(case when i <= 3 then p1 when i = 5 then p2 else pf end, r) end)->>'id')::uuid;
  end loop;
  -- filed in one go, so all at one instant, when their ids decide (real ones have a time each): the home's three are named here in that order
  select array_agg(z.id order by z.id), array_agg(z.key order by z.id) into dd3, kk3 from unnest(d[1:3], k[1:3]) z(id, key); d := dd3 || d[4:6]; k := kk3 || k[4:8];
  n := n + 1; perform public.agent_profile_picture(null, p2, 'header', '{}'); if exists (select 1 from public.home_looks where property_id = p2) then bad := bad || '"Choose for me" kept an empty row; '; end if;
  r := public.agent_profile_pics(null, p1); n := n + 1; if r->'circle'->>'doc' <> d[1]::text or r->'header'->>'doc' <> d[2]::text or r->'circle'->>'auto' <> 'true' then bad := bad || 'first and second: ' || r::text || '; '; end if;
  r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> d[5]::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'one photo does both; '; end if;
  r := public.agent_profile_pics(mere, null); n := n + 1; if r->'circle'->>'doc' <> d[4]::text or r->'header'->>'doc' <> d[2]::text or r->'header'->>'home' <> p1::text then bad := bad || 'a person''s: ' || r::text || '; '; end if;
  -- his order moves them (082 saves it with app.photo_order on)
  perform set_config('app.photo_order', 'on', true); update public.property_documents set position = 1 where id = d[3]; update public.property_documents set position = 2 where id = d[1]; perform set_config('app.photo_order', 'off', true);
  r := public.agent_profile_pics(null, p1); n := n + 1; if r->'circle'->>'doc' <> d[3]::text or r->'header'->>'doc' <> d[1]::text then bad := bad || 'his order isn''t followed; '; end if;
  -- a screenshot is only a picture if he picks it; the card's picture (063) comes before the first photo
  x := 'properties/' || p2 || '/docs/' || k[7] || '-post.png'; insert into storage.objects (bucket_id, name, metadata) values ('property-files', x, '{"mimetype":"image/png","size":2048}'), ('property-files', 'properties/' || p2 || '/docs/' || k[7] || '.thumb.jpg', '{"mimetype":"image/jpeg","size":200}');
  dd := (public.agent_repo_add(p2, jsonb_build_object('key', k[7], 'kind', 'Post or listing screenshot', 'name', 'post.png', 'path', x, 'thumb_path', 'properties/' || p2 || '/docs/' || k[7] || '.thumb.jpg', 'mime_type', 'image/png', 'size_bytes', 2048, 'sha256', sha, 'taken_at', '2020-01-01T10:00:00Z'))->>'id')::uuid;
  r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> d[5]::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'a screenshot shows by itself; '; end if;
  perform public.agent_lead_card(l3, dd); r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> dd::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'the card''s picture isn''t in the circle; '; end if;
  n := n + 1; begin perform public.agent_photo_video(dd, 'properties/' || p2 || '/docs/x.mp4'); bad := bad || 'a video on a screenshot; '; exception when others then if sqlerrm <> 'A video goes with its own still photo' then bad := bad || sqlerrm || '; '; end if; end; perform public.agent_lead_card(l3, null);
  -- whose home heads a person: not a past owner's, nor a neighbour's though they are the one to connect with
  n := n + 1; if public.agent_profile_pics(sam, null)->'header' <> 'null'::jsonb then bad := bad || 'a past owner''s old home heads them; '; end if;
  update public.lead_people set part = 'neighbour' where lead_id = l3 and contact_id = ana; update public.crm_property_links set is_current = false where contact_id = ana and property_id = p2; n := n + 1; if public.agent_profile_pics(ana, null)->'header' <> 'null'::jsonb then bad := bad || 'a neighbour is given the home; '; end if;
  update public.lead_people set part = 'co_owner' where lead_id = l3 and contact_id = ana; n := n + 1; if public.agent_profile_pics(ana, null)->'header'->>'home' is distinct from p2::text then bad := bad || 'a co-owner isn''t; '; end if;
  n := n + 1; if public.agent_profile_pics(null, p2)->'none' <> '{"circle":false,"header":false}'::jsonb then bad := bad || 'none, never set; '; end if;
  -- picking, moving, choosing for him, none
  r := public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2], 'x', 20.126, 'y', 80, 'zoom', 1.5, 'rude', 'x')); n := n + 1; if r->'circle'->>'doc' <> d[2]::text or r->'circle'->>'x' <> '20.13' or r->'circle' ? 'rude' or r->'header'->>'doc' <> d[3]::text then bad := bad || 'a pick: ' || r::text || '; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', '{"none":true}'); n := n + 1; if r->'header' <> 'null'::jsonb or r->'circle'->>'doc' <> d[2]::text or not (public.agent_profile_pics(null, p1)->'none'->>'header')::boolean then bad := bad || 'show none; '; end if;
  n := n + 1; if public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb then bad := bad || 'a home showing none still heads its owner; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', null); r := public.agent_profile_picture(null, p1, 'circle', '{}'); n := n + 1; if (select look from public.home_looks where property_id = p1) <> '{}'::jsonb or r->'circle'->>'doc' <> d[3]::text then bad := bad || 'choose for me; '; end if;
  -- the same pick twice writes nothing
  perform public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2])); select ctid::text into x from public.home_looks where property_id = p1; perform public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2]));
  n := n + 1; if x <> (select ctid::text from public.home_looks where property_id = p1) then bad := bad || 'the same pick is written twice; '; end if;
  -- a removed photo stops showing, and comes back when it is restored
  update public.property_documents set archived_at = now() where id = d[2]; n := n + 1; if public.agent_profile_pics(null, p1)->'circle'->>'doc' <> d[3]::text then bad := bad || 'a removed photo still shows; '; end if;
  update public.property_documents set archived_at = null where id = d[2]; n := n + 1; if public.agent_profile_pics(null, p1)->'circle'->>'doc' <> d[2]::text then bad := bad || 'a restored pick is lost; '; end if;
  -- what can't be picked
  for r in select unnest(array[jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[4])), jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[5])), jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[1], 'zoom', 9)), jsonb_build_object('s', 'header', 'p', jsonb_build_object('doc', d[1], 'x', -1)),
      jsonb_build_object('s', 'top', 'p', '{}'::jsonb), jsonb_build_object('s', 'circle', 'p', '{"doc":"nonsense"}'::jsonb), jsonb_build_object('s', 'header', 'p', '[]'::jsonb), jsonb_build_object('s', 'header', 'p', jsonb_build_object('clip', gen_random_uuid()))]) loop
    n := n + 1; begin perform public.agent_profile_picture(null, p1, r->>'s', r->'p'); bad := bad || 'could pick ' || r::text || '; '; exception when others then null; end;
  end loop;
  n := n + 1; begin perform public.agent_profile_picture(mere, p1, 'circle', '{}'); bad := bad || 'two profiles at once; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(null, null, 'circle', '{}'); bad := bad || 'no profile; '; exception when others then null; end;
  -- a person: the circle is 099's picture, with Undo; the header can be a photo of their home, never of someone else's
  r := public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[4], 'zoom', 2)); n := n + 1; if (select card_doc_id from public.crm_contacts where id = mere) is distinct from d[4] or r->'circle'->>'zoom' <> '2.00' or r->'circle'->>'auto' <> 'false' then bad := bad || 'a person''s circle: ' || r::text || '; '; end if;
  n := n + 1; select count(*) into i from public.crm_contact_changes where contact_id = mere and what = 'picture'; perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[4], 'zoom', 2.5)); if i <> 1 or i <> (select count(*) from public.crm_contact_changes where contact_id = mere and what = 'picture') then bad := bad || 'moving a picture fills their history; '; end if;
  r := public.agent_profile_picture(mere, null, 'circle', '{"none":true}'); n := n + 1; if r->'circle' <> 'null'::jsonb or (select card_doc_id from public.crm_contacts where id = mere) is not null then bad := bad || 'a person showing none; '; end if;
  perform public.agent_person_card(mere, d[4]); n := n + 1; if public.agent_profile_pics(mere, null)->'circle'->>'doc' <> d[4]::text or (public.agent_profile_pics(mere, null)->'none'->>'circle')::boolean then bad := bad || '"Use as their picture" doesn''t show after Show none; '; end if;
  update public.property_documents set archived_at = now() where id = d[4]; perform public.agent_profile_pics(mere, null); n := n + 1; if (public.agent_profile_pics(mere, null)->'none'->>'circle')::boolean then bad := bad || 'an old Show none came back; '; end if; update public.property_documents set archived_at = null where id = d[4];
  r := public.agent_profile_picture(mere, null, 'header', jsonb_build_object('doc', d[1])); n := n + 1; if r->'header'->>'doc' <> d[1]::text or r->'header' ? 'home' then bad := bad || 'their home''s photo as a header; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'header', jsonb_build_object('doc', d[5])); bad := bad || 'someone else''s home as a header; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[1])); bad := bad || 'a home in a person''s circle; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(ana, null, 'circle', jsonb_build_object('doc', d[4])); bad := bad || 'another person''s photo; '; exception when others then null; end;
  -- a clip from the Header library, header only
  js := 'clips/rbop-' || clip || '.mp4'; if to_regclass('storage.buckets') is not null then insert into storage.objects (bucket_id, name, metadata) values ('header-library', js, '{"mimetype":"video/mp4","size":9000}'); end if;
  insert into public.header_clips (id, title, path) values (clip, 'Rbop clip', js);
  r := public.agent_profile_picture(mere, null, 'header', jsonb_build_object('clip', clip, 'bright', 1.2)); n := n + 1; if r->'header'->>'clip' <> clip::text or r->'header'->>'credit' <> 'DunedinNZ' or r->'header'->>'bright' <> '1.20' then bad := bad || 'a clip: ' || r::text || '; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('clip', clip)); bad := bad || 'a clip in the circle; '; exception when others then null; end;

  update public.header_clips set is_default = false, archived_at = now() where id = clip; n := n + 2; if public.agent_profile_pics(mere, null)->'header'->>'clip' <> clip::text then bad := bad || 'a clip in use stopped when it was archived; '; end if;
  begin perform public.agent_profile_picture(null, p2, 'header', jsonb_build_object('clip', clip)); bad := bad || 'an archived clip picked; '; exception when others then null; end;

  -- ── 106: a video beside its photo ──
  x := 'properties/' || p1 || '/photos/' || k[1];
  n := n + 1; begin perform public.agent_photo_video(d[1], x || '.mp4'); bad := bad || 'a video not there yet; '; exception when others then if sqlerrm <> 'The video hasn''t arrived yet' then bad := bad || sqlerrm || '; '; end if; end;
  insert into storage.objects (bucket_id, name, metadata) values ('profile-video', x || '.mp4', '{"mimetype":"video/mp4","size":15000000}'), ('profile-video', x || '.webm', '{"mimetype":"video/webm","size":60000000}'), ('profile-video', 'properties/' || p1 || '/photos/' || k[3] || '.mp4', '{"mimetype":"video/mp4","size":99}');
  n := n + 1; begin perform public.agent_photo_video(d[1], 'properties/' || p1 || '/photos/' || k[3] || '.mp4'); bad := bad || 'another photo''s video; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_photo_video(d[1], x || '.webm'); bad := bad || 'a video over 50 MB; '; exception when others then if sqlerrm <> 'Videos can be up to 50 MB' then bad := bad || sqlerrm || '; '; end if; end;
  r := public.agent_photo_video(d[1], x || '.mp4'); r2 := public.agent_photo_video(d[1], x || '.mp4'); n := n + 1; if r->>'existing' <> 'false' or r2->>'existing' <> 'true' then bad := bad || 'a video sent twice; '; end if;
  n := n + 1; if (select video_mime || video_bytes from public.property_documents where id = d[1]) <> 'video/mp415000000' then bad := bad || 'its type and size; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', jsonb_build_object('doc', d[1])); n := n + 1; if r->'header'->>'video' <> x || '.mp4' or r->'header'->>'video_bytes' <> '15000000' or r->'header'->>'path' <> x || '.jpg' then bad := bad || 'a video header: ' || r::text || '; '; end if;
  n := n + 1; begin update public.property_documents set video_path = null where id = d[1]; bad := bad || 'a filed video taken off; '; exception when others then null; end;
  n := n + 1; begin update public.property_documents set video_bytes = 1 where id = d[1]; bad := bad || 'a filed video''s size changed; '; exception when others then null; end;
  update public.property_documents set video_bytes = 1 where id = d[3]; n := n + 1; if (select video_bytes from public.property_documents where id = d[3]) is not null then bad := bad || 'a size with no video; '; end if;
  -- the tiles
  r := public.agent_profile_circles(); n := n + 1; if r->'people'->mere::text->>'doc' <> d[4]::text or r->'homes'->p1::text->>'doc' <> d[2]::text or r->'people' ? ana::text or r->'homes'->p2::text->>'doc' <> d[5]::text then bad := bad || 'the tiles'' circles; '; end if;
  -- Removed: a home there heads nobody, and opens for nobody
  perform public.agent_profile_picture(mere, null, 'header', null);
  update public.properties set profile_only = false where id = p1;
  insert into public.record_shelf (kind, record_id, state) values ('property', p1, 'removed') on conflict (kind, record_id) do update set state = 'removed';
  n := n + 1; if public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb or public.agent_profile_circles()->'homes' ? p1::text or exists (select 1 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = p1::text) then bad := bad || 'a home in Removed still shows; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(null, p1, 'circle', '{}'); bad := bad || 'a home in Removed changed; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_home_profile(p1); bad := bad || 'a home in Removed opened; '; exception when others then null; end;
  update public.record_shelf q set kept = coalesce(q.kept, '{}'::jsonb) || jsonb_build_object('joined_to', p2) where kind = 'property' and record_id = p1; n := n + 1; if public.agent_profile_kept('home', p1) <> p2 then bad := bad || 'a joined home''s address; '; end if;
  raise exception 'ROLLBACK % checks: %', n, case when bad = '' then 'ok' else 'WRONG ' || bad end;
end $t$;
