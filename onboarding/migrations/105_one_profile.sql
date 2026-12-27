-- 105 (holding number: the next free one is taken at go-live). ONE PROFILE PER PERSON AND PER PROPERTY.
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
