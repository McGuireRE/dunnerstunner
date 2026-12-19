-- 069: the Dunedin Sales Report follow-up (onboarding/SALES-REPORT-PLAN.md, "Follow-up (19 Dec 2026)"). Tim's answers "1 yes 2 yes 3 yes
-- 4 yes" (18 December 2026, 7:42pm, and 19 December 2026, 12:41pm) to the storyboard of 18 December, and "build it" (19 December,
-- 12:37pm). Written and tested on the local stand-in only; NOT applied. Additive: new columns on report_signups (068), new functions,
-- three new triggers, and one function replaced from its live body with fields added (agent_report_signups, marked 069). Nothing is
-- dropped. No new table. The public report page, the door (fn/sales_report.ts) and every report_public_* function are unchanged.
--
-- What it adds (all Tim-only: agent functions, is_agent, closed to anon; nothing reaches the public report or any vendor page):
--   1. Waiting to open. agent_report_waiting(): the sign-ups never opened (no person and no lead is made from them, as before: anyone
--      can type an email), for Leads' dashed "Waiting to open" rows: the name as typed, when, where they came in, when it goes (068's
--      30-day removal, unchanged).
--   2. Relab, looked up ONCE per person. A sign-up that has been opened (it has a lead) is "waiting for Relab" until Claude's run
--      (onboarding/REPORT-RELAB-RUN.md, in Tim's Chrome, signed in as him) files what Relab shows for that ONE name:
--        agent_report_relab_waiting()             the opened sign-ups not yet looked up (name, the address they typed if any, its
--                                                 suburb, the suburbs they looked at), oldest first, at most 20
--        agent_report_relab_fill(signup, finds)   up to 5 owner matches [{address, suburb, since}] or [] for "none found", once only:
--                                                 a sign-up already filled is never written over (answers already)
--        agent_report_relab_tick(signup, choice)  Tim's tick: 0 to 4 (one of the finds) or -1 ("None of these"), once only
--      A ticked home, when they typed no address of their own, goes through exactly 068's path for an address given on the report
--      (lead_property_for; only a NEW place on Tim's records; only while the lead is as the report made it: open, buyer-style with no
--      property, not yet connected, the sign-up's own person still on it): the lead becomes a seller lead at that profile-only place,
--      the sign-up's own person its owner (person_links, lead_people part, crm_property_links source 'lead', the open step's place).
--      An address already on Tim's records is never joined: a line in the lead's notes instead (068's rule). Owner details stay on the
--      sign-up and Tim's screens only.
--   3. "Lives in" (report_lives_in): the address they typed (068's optional step) wins; else the ticked Relab home; with both and
--      different, "other" carries the Relab home for the small note. Relab found nothing or Tim ticked "None of these", and no address
--      typed: "none" (shown as "Not an owner on Relab").
--   4. agent_report_follow(): per sales-report lead, Lives in and the suburbs looked at, for the Leads cards. agent_report_moves(): the
--      "Where people look from" counts, lives-in suburb to looked-at suburb, sign-ups of the last 90 days, with who.
--   5. The follow-up trail (reminders, never emails), as the lead's one open step (crm_tasks with lead_id, source 'report_trail:N'):
--        report_trail_start  after the first open joins a NEW lead (report_signups.lead_id set), on an open, unconnected, not-file lead
--                            with no open step and no trail before: "Call <first name>", due in a day. It runs inside 068's join, so
--                            inside its nowait retry block: the lead is the join's own (new, or held nowait), as is the person.
--        report_trail_next   (deferred to the end of Tim's own transaction) when a trail step is ticked done: the next, "Week check:
--                            call <first name>" due 7 days after the sign-up, then "Month check: call <first name>" due 30 days
--                            after; never sooner than 3 days after the last one was ticked (a call made late is not followed by
--                            another call due at once). Only while the lead is open, not a file, not connected and has no open
--                            step (so Tim's own new step in the same tap wins, and a second open step is never made).
--        report_trail_stop   when a lead is closed, made a file or connected ("I've connected"): its open trail step is ticked done,
--                            so the trail stops. Reopening does not start it again.
--      068's "Ask Tim to call me" finds the trail's open step and brings it forward (its own rule: one open step per lead).
--   6. agent_report_signups (068) also answers the Relab fields and Lives in.
--
-- Locks: agent_report_relab_tick changes leads, people links and owner links, so it follows 068's report_public_more rule: every row it
-- will change (the sign-up, the lead, its lead_people, their person_links rows, its open step, the sign-up's own person and the records
-- a "Same person" join kept, the lead's person and place held against removal, and lead_property_for's address lock) is taken in one
-- begin ... exception when lock_not_available block, each nowait; if any is held it lets go of all, pauses (0.05 to 0.4 s, jittered)
-- and tries again, 8 tries, then answers busy with nothing kept. What it chooses (the sign-up's state, the person, the lead's shape) is
-- read inside the block, after the locks. agent_report_relab_fill writes only the sign-up row (it may wait there briefly for a visitor's
-- steps, which hold it at most about 2.4 s while they try). The trail triggers write only crm_tasks rows of a lead whose row the
-- transaction already holds (the join's lead, Tim's lead in agent_lead_step or the lead being updated).

-- ═══════════════ the sign-up's Relab fields (all bounded) ═══════════════
alter table public.report_signups
  add column relab_state text check (relab_state in ('found', 'none')),   -- null: waiting for Relab (once it has a lead)
  add column relab_finds jsonb not null default '[]'::jsonb
    check (jsonb_typeof(relab_finds) = 'array' and jsonb_array_length(relab_finds) <= 5 and length(relab_finds::text) <= 2000),
  add column relab_looked_at timestamptz,
  add column relab_pick smallint check (relab_pick between -1 and 4),   -- Tim's tick: a find's place in relab_finds, or -1 "None of these"
  add column relab_ticked_at timestamptz;
alter table public.report_signups
  add constraint report_signups_relab_check check ((relab_state is null) = (relab_looked_at is null)
    and (relab_pick is null) = (relab_ticked_at is null)
    and (relab_pick is null or relab_state is not null)
    and (relab_pick is null or relab_pick < jsonb_array_length(relab_finds))
    and (relab_state is distinct from 'none' or jsonb_array_length(relab_finds) = 0)
    and (relab_state is distinct from 'found' or jsonb_array_length(relab_finds) > 0));

-- ═══════════════ helpers (nobody may call them directly) ═══════════════
-- the suburb of an address as typed ("12 Sample Street, Saint Clair" is Saint Clair): the last part after a comma that has letters and
-- no digits, in the report's one spelling (report_suburb: "St Clair" is "Saint Clair"); '' when there is none
create function public.report_addr_suburb(p text) returns text language sql immutable set search_path = public as $$
  select coalesce((select public.report_suburb(left(btrim(x), 60)) from unnest(string_to_array(coalesce(p, ''), ',')) with ordinality as u(x, o)
    where o > 1 and btrim(x) ~ '[[:alpha:]]{2}' and btrim(x) !~ '[0-9]' order by o desc limit 1), '')
$$;
-- where they live, for Tim: {source, address, suburb, other}. source: typed (the address they gave on the report wins), relab (the home
-- Tim ticked), none (Relab found nothing, or Tim ticked "None of these", and no address typed), tick (finds wait for Tim's tick), wait
-- (waiting for Relab), off (never opened, so never looked up). other: the ticked Relab home when it differs from the typed address.
create function public.report_lives_in(s public.report_signups) returns jsonb language sql stable set search_path = public as $$
  select case
    when s.address <> '' then jsonb_build_object('source', 'typed', 'address', s.address, 'suburb', public.report_addr_suburb(s.address),
      'other', case when f.a is not null and lower(regexp_replace(f.a, '[^a-z0-9]', '', 'gi')) <> lower(regexp_replace(s.address, '[^a-z0-9]', '', 'gi')) then f.a end)
    when f.a is not null then jsonb_build_object('source', 'relab', 'address', f.a, 'suburb', f.sb)
    when s.relab_state = 'none' or s.relab_pick = -1 then jsonb_build_object('source', 'none')
    when s.relab_state = 'found' then jsonb_build_object('source', 'tick')
    when s.lead_id is not null then jsonb_build_object('source', 'wait')
    else jsonb_build_object('source', 'off') end
  from (select case when s.relab_pick >= 0 then concat_ws(', ', nullif(s.relab_finds->s.relab_pick->>'address', ''), nullif(s.relab_finds->s.relab_pick->>'suburb', '')) end a,
               case when s.relab_pick >= 0 then coalesce(s.relab_finds->s.relab_pick->>'suburb', '') end sb) f
$$;

-- ═══════════════ 1. Waiting to open ═══════════════
-- the sign-ups never opened: nothing is made from them (anyone can type an email). The name as typed, when, where they came in, and
-- when 068's 30-day removal takes them. Never the email or mobile: not proven.
create function public.agent_report_waiting() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'created_at', s.created_at,
      'last_sent_at', s.last_sent_at, 'via', s.via, 'tag', s.tag, 'goes_at', coalesce(s.last_sent_at, s.created_at) + interval '30 days') order by s.created_at desc), '[]'::jsonb)
    from public.report_signups s where s.opened_at is null and coalesce(s.last_sent_at, s.created_at) >= now() - interval '30 days');
end $$;

-- ═══════════════ 2. Relab, once per person ═══════════════
-- for Claude's run (REPORT-RELAB-RUN.md): the opened sign-ups with a lead still open and not a file, not yet looked up. Only these names
-- are ever searched; never a sweep, never an area. At most 20 a run, oldest first.
create function public.agent_report_relab_waiting() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'first_name', w.first_name, 'last_name', w.last_name, 'address', w.address,
      'suburb', public.report_addr_suburb(w.address), 'looked_at', to_jsonb(w.suburbs_viewed)) order by w.opened_at, w.id), '[]'::jsonb)
    from (select s.* from public.report_signups s join public.leads l on l.id = s.lead_id
           where s.relab_state is null and s.opened_at is not null and s.dismissed_at is null and l.status = 'open' and l.became_file_at is null
           order by s.opened_at, s.id limit 20) w);
end $$;

-- Claude's run files what Relab shows for that one name: up to 5 homes whose owner matches it ([{address, suburb, since}], since the
-- year owned when Relab shows it), or [] for "none found". Once only: a sign-up already looked up is never written over (answers
-- already, so a run repeated after a lost reply is harmless). Only the homes' addresses: never anyone else's name.
create function public.agent_report_relab_fill(p_signup uuid, p_finds jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; f jsonb; out jsonb := '[]'::jsonb; a text; sb text; yr int; y0 int := extract(year from now() at time zone 'Pacific/Auckland')::int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_finds) is distinct from 'array' then raise exception 'The finds must be a list (an empty list for none found)'; end if;
  if jsonb_array_length(p_finds) > 5 then raise exception 'At most 5 homes: if more owners have this name, send the 5 that fit best'; end if;
  for f in select e from jsonb_array_elements(p_finds) e loop
    if jsonb_typeof(f) is distinct from 'object' or exists (select 1 from jsonb_object_keys(f) k where k not in ('address', 'suburb', 'since')) then
      raise exception 'Each home is {address, suburb, since}';
    end if;
    a := btrim(regexp_replace(coalesce(f->>'address', ''), '\s+', ' ', 'g'));
    sb := public.report_suburb(btrim(regexp_replace(coalesce(f->>'suburb', ''), '\s+', ' ', 'g')));
    if length(a) < 5 or length(a) > 200 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}' or a ~ '[<>"\\{}]' then raise exception 'A home''s address can''t be read: %', left(a, 60); end if;
    if length(sb) > 60 or (sb <> '' and sb !~ '^[[:alpha:]][[:alpha:] .''-]*$') then raise exception 'A home''s suburb can''t be read'; end if;
    yr := null;
    if f ? 'since' and jsonb_typeof(f->'since') <> 'null' then
      if coalesce(f->>'since', '') !~ '^[0-9]{4}$' or (f->>'since')::int < 1900 or (f->>'since')::int > y0 then raise exception 'The year owned since can''t be read'; end if;
      yr := (f->>'since')::int;
    end if;
    out := out || jsonb_build_array(jsonb_build_object('address', a, 'suburb', sb, 'since', yr));
  end loop;
  select * into s from public.report_signups where id = p_signup for update;
  if s.id is null then raise exception 'That sign-up isn''t there any more'; end if;
  if s.lead_id is null then raise exception 'That sign-up hasn''t been opened, so it isn''t looked up'; end if;
  if s.relab_state is not null then return jsonb_build_object('ok', true, 'already', true, 'state', s.relab_state); end if;
  update public.report_signups set relab_state = case when jsonb_array_length(out) > 0 then 'found' else 'none' end, relab_finds = out, relab_looked_at = now()
   where id = s.id returning * into s;
  return jsonb_build_object('ok', true, 'state', s.relab_state, 'n', jsonb_array_length(out));
end $$;

-- Tim's tick: one of the finds (0 to 4) or -1 "None of these". Once only (the same tick again answers again). A ticked home, when they
-- typed no address of their own, is their home: 068's path for an address given on the report (see the head of this file). Every row
-- of Tim's records it changes is taken at once without waiting, or none is and it tries again shortly (068's rule; 8 tries, then busy).
create function public.agent_report_relab_tick(p_signup uuid, p_choice int) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; hops int; a text; pid uuid; made boolean; isfile boolean;
  onlead boolean; note text; linked boolean := false;
  pre text := 'Relab, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_choice is null or p_choice < -1 or p_choice > 4 then raise exception 'Choose one of the homes, or None of these'; end if;
  for i in 1 .. 8 loop
    begin
      -- everything is read after its lock, inside the block (a retry reads it all afresh)
      select * into s from public.report_signups where id = p_signup for no key update nowait;
      if s.id is null then raise exception 'That sign-up isn''t there any more'; end if;
      if s.relab_state is null then raise exception 'Relab hasn''t been looked at for them yet'; end if;
      if s.relab_pick is not null then
        if s.relab_pick = p_choice then return jsonb_build_object('ok', true, 'again', true, 'lives', public.report_lives_in(s)); end if;
        raise exception 'You have already ticked for them';
      end if;
      if p_choice >= jsonb_array_length(s.relab_finds) then raise exception 'That home isn''t one of Relab''s finds for them'; end if;
      a := case when p_choice >= 0 then concat_ws(', ', nullif(s.relab_finds->p_choice->>'address', ''), nullif(s.relab_finds->p_choice->>'suburb', '')) end;
      l := null; c := null; k := null; hops := 0;
      if s.lead_id is not null then
        select * into l from public.leads where id = s.lead_id for no key update nowait;
        perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
        perform 1 from public.person_links x
         where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
         for no key update of x nowait;
        perform 1 from public.crm_tasks x where x.lead_id = s.lead_id and x.done_at is null for no key update nowait;
      end if;
      -- the sign-up's own person, as 068 finds them (never the lead's person to connect with first): their record, or the record a
      -- "Same person" join kept (joined_to, at most 5 joins)
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
      end if;
      if l.contact_id is not null then perform 1 from public.crm_contacts where id = l.contact_id for key share nowait; end if;
      if l.property_id is not null then perform 1 from public.properties where id = l.property_id for key share nowait; end if;
      if a is not null and s.address = '' and not pg_try_advisory_xact_lock(hashtext('lw1-address:' || lower(public.lead_addr(a)))) then
        raise exception using errcode = 'lock_not_available', message = 'The address is busy';
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  -- (068) after a "Same person" join, the record it kept, while it is on this lead and holds the proven email
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id and l.id is not null
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and exists (select 1 from public.crm_contact_methods m where m.contact_id = k.id and m.kind = 'email' and m.value_norm = s.email) then
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id;
  end if;
  update public.report_signups set relab_pick = p_choice, relab_ticked_at = now() where id = s.id returning * into s;
  onlead := c.id is not null and l.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  -- the typed address wins: a ticked home is only kept on the sign-up (Lives in shows the typed one, with a note when they differ)
  if a is not null and s.address = '' and l.id is not null then
    if l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      note := pre || 'you ticked ' || a || ' as their home. It was not linked to them, because ' || case
        when not onlead then case when c.id is null then 'their record was joined or removed' else 'they are no longer one of the people on this lead' end
        when l.status <> 'open' then 'this lead is closed'
        when l.connected_at is not null then 'you have connected with them, so the lead is yours to shape'
        else 'this lead already has a place' end || '.';
    else
      -- exactly 068's path for an address given on the report
      select x.property_id, x.made into pid, made from public.lead_property_for(a) x;
      select not profile_only into isfile from public.properties where id = pid;
      if made and not coalesce(isfile, true) and not public.property_is_removed(pid) then
        update public.leads set kind = 'seller', property_id = pid, place = case when coalesce(btrim(place), '') = '' then left(a, 300) else place end where id = l.id;
        update public.person_links set property_id = pid, role = case when contact_id = c.id then 'owner' else role end, updated_at = now() where source = 'lead' and source_id = l.id;
        update public.person_links set property_id = pid, updated_at = now() where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id);
        update public.lead_people set part = 'owner' where lead_id = l.id and contact_id = c.id;
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
        values (c.id, pid, 'owner', true, current_date, 'lead')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end,
          ended_on = case when x.source = 'lead' then null else x.ended_on end;
        update public.crm_tasks set property_id = pid where lead_id = l.id and done_at is null;
        note := pre || 'you ticked ' || a || ' as their home, so they are its owner on this lead.';
        linked := true;
      elsif coalesce(isfile, true) or public.property_is_removed(pid) then
        note := pre || 'you ticked ' || a || ' as their home. It is already a property file or in Removed, so this lead was not joined to it.';
      else
        note := pre || 'you ticked ' || a || ' as their home. It is already on your leads, so this lead was not joined to it.';
      end if;
    end if;
  end if;
  if note is not null then
    update public.leads set notes = left(concat_ws(E'\n', nullif(notes, ''), note), 20000) where id = l.id;
  end if;
  return jsonb_build_object('ok', true, 'linked', linked, 'lives', public.report_lives_in(s));
end $$;

-- ═══════════════ 4. Lives in, looking at; where people look from ═══════════════
-- per sales-report sign-up with a lead: Lives in and the suburbs looked at (as the page's slugs), for Leads' cards
create function public.agent_report_follow() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'lead_id', s.lead_id, 'first_name', s.first_name, 'lives', public.report_lives_in(s),
      'looked_at', to_jsonb(s.suburbs_viewed), 'open_count', s.open_count) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id is not null);
end $$;
-- "Where people look from": sign-ups of the last 90 days that were opened, each lives-in suburb ("Unknown" when not known) to each
-- suburb looked at, counted, with who (name as typed and their lead). Most first, at most 30 lines.
create function public.agent_report_moves() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('from', m.fr, 'to', m.tt, 'n', m.n, 'who', m.who) order by m.n desc, m.fr, m.tt), '[]'::jsonb)
    from (select p.fr, p.tt, count(*) n, jsonb_agg(jsonb_build_object('lead_id', p.lead_id, 'name', p.nm) order by p.nm) who
            from (select coalesce(nullif(public.report_lives_in(s)->>'suburb', ''), 'Unknown') fr, v.tt, s.lead_id, s.first_name || ' ' || s.last_name nm
                    from public.report_signups s cross join lateral unnest(s.suburbs_viewed) as v(tt)
                   where s.opened_at is not null and s.created_at >= now() - interval '90 days') p
           group by p.fr, p.tt order by count(*) desc, p.fr, p.tt limit 30) m);
end $$;

-- ═══════════════ 5. the follow-up trail (reminders as the lead's one open step; never emails) ═══════════════
-- the first step, when the first open joins a lead (068's report_signup_join sets report_signups.lead_id, inside its retry block, on a
-- lead it made or holds): "Call <first name>", due in a day, only on a lead open, not a file, not connected, with no open step and no
-- trail before (a reused lead never starts again)
create function public.report_trail_start() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  select * into l from public.leads where id = new.lead_id;
  if l.id is null or l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null or coalesce(l.came_from, '') not like 'Dunedin sales report%' then return null; end if;
  if exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%')) then return null; end if;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
  values (left('Call ' || new.first_name, 200), now() + interval '1 day', l.contact_id, l.property_id, 'report_trail:1', l.id);
  return null;
end $$;
create trigger report_trail_start after update of lead_id on public.report_signups for each row
  when (old.lead_id is null and new.lead_id is not null) execute function public.report_trail_start();

-- the next step, at the end of the transaction that ticked a trail step done: a week after the sign-up, then a month (never sooner than
-- 3 days from the tick),
-- only while the lead is open, not a file, not connected and has no open step (Tim's own new step in the same tap wins)
create function public.report_trail_next() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads; st int := nullif(split_part(new.source, ':', 2), '')::int; nx int; s public.report_signups;
begin
  nx := case st when 1 then 7 when 7 then 30 end;
  if nx is null then return null; end if;
  select * into l from public.leads where id = new.lead_id;
  if l.id is null or l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null then return null; end if;
  if exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source = 'report_trail:' || nx)) then return null; end if;
  select * into s from public.report_signups where lead_id = l.id order by created_at limit 1;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
  values (left(case nx when 7 then 'Week check: call ' else 'Month check: call ' end || coalesce(s.first_name, 'them'), 200),
    greatest(coalesce(s.created_at, l.created_at) + make_interval(days => nx), now() + interval '3 days'), l.contact_id, l.property_id, 'report_trail:' || nx, l.id);
  return null;
end $$;
create constraint trigger report_trail_next after update of done_at on public.crm_tasks deferrable initially deferred for each row
  when (old.done_at is null and new.done_at is not null and new.source like 'report\_trail:%') execute function public.report_trail_next();

-- the trail stops when the lead is closed, made a file or connected ("I've connected"): its open trail step is ticked done. The lead's
-- row is the updater's already (an update holds it), and every function that holds a lead's open step took the lead first.
create function public.report_trail_stop() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.crm_tasks set done_at = now() where lead_id = new.id and done_at is null and source like 'report\_trail:%';
  return null;
end $$;
create trigger report_trail_stop after update of status, connected_at, became_file_at on public.leads for each row
  when ((old.status = 'open' and new.status <> 'open') or (old.connected_at is null and new.connected_at is not null)
     or (old.became_file_at is null and new.became_file_at is not null)) execute function public.report_trail_stop();

-- ═══════════════ 6. agent_report_signups (068, replaced from its live body; the fields marked 069 added) ═══════════════
create or replace function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at)
      -- 069: Relab's finds and Tim's tick, and Lives in
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s)) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id = p_lead);
end $$;

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_addr_suburb(text), public.report_lives_in(public.report_signups), public.report_trail_start(), public.report_trail_next(),
  public.report_trail_stop() from public, anon, authenticated;
revoke all on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() from public, anon;
grant execute on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() to authenticated;
