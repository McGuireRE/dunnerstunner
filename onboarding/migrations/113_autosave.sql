-- 113 (holding number): saving as you type (Tim's card "Build it", 11:04am NZDT 28 December 2026). NOT applied. The brief: AUTOSAVE-PLAN.md.
-- Undo: 113_autosave_undo.sql.
--
-- WHAT IT IS
--   A page sends the boxes that changed, with what each held when he began. If another device has changed one of them since, nothing is written and
--   both versions come back for him to choose ({ok: false, stale: {box: its words}}). Otherwise it is saved, and what was kept comes back
--   ({ok: true, now: {box: words}}).
--   The long pages (an appraisal's set-up, a template, a draft agreement) send the record as the page last saw it: if it has moved since, nothing is
--   written and the page reads it again ({ok: false, moved: true}).
--
-- NO FUNCTION LIVE IS REWRITTEN. One gains a line: 097's double_known, the list of everything that points at a person, is told about the new table, or an
--   open visit would stop two people being joined ("something new points at them"). Each agent_..._keep checks is_agent() and hands the work to the function the page's Save called, so every check, limit and
--   trigger stays where it is. The one exception is a person's notes and wants: agent_contact_save writes a line in their history each time, and a line
--   can never be changed (crm_contact_changes_immutable), so typing would leave a line for each pause. Here the same two updates are made, and ONE line
--   is written for a visit to the page, when it ends: as he leaves. One cut short (the page closed, no signal) goes on if he is back within half an hour,
--   on this device or another; after that its line is written the next time any person's page keeps something or is left, dated when its last word was.
--   tests/autosave-rollback.sql holds the two against each other.
--
-- NEVER BY ITSELF. No name, phone, email or address, nothing on an agreement that anyone else can see (sent, signed, or with a lawyer), nothing on a sent
--   appraisal. None of these functions sends, signs, locks, shares or closes anything.
--
-- crm_keep_visits is what his history is waiting for: a row for each visit under way, gone once its line is written. It keeps no foreign key: Tell
--   Claude's Undo (111) looks at every row that points at a person, and a visit is not something that happened to them.

create table public.crm_keep_visits (
  contact_id uuid not null,
  visit text not null check (length(visit) between 1 and 64),
  what text not null check (what in ('notes', 'seller', 'buyer')),
  target uuid,                    -- the want, for seller and buyer
  was jsonb not null,             -- before the visit
  last jsonb not null,            -- as this visit last left it
  last_at timestamptz not null default clock_timestamp(),
  writer text not null default '',  -- who was signed in
  primary key (contact_id, visit, what)
);
alter table public.crm_keep_visits enable row level security;   -- and no policy: only the functions below
revoke all on public.crm_keep_visits from public, anon, authenticated;
-- 097's list of everything that points at a person: a visit stays with the record it was about, as that record's history does
do $k$ declare def text; ln text := E'from (values\n    (''person'', ''crm_keep_visits.contact_id'', ''stays'', ''what was being typed about them; its line goes in the history of the record it was typed on''),   -- 113';
begin
  if to_regprocedure('public.double_known(text)') is null then raise exception '113: put 097 (Data care) live first'; end if;
  def := pg_get_functiondef('public.double_known(text)'::regprocedure);
  if def like '%crm\_keep\_visits.contact\_id%' then return; end if;
  if (length(def) - length(replace(def, 'from (values', ''))) <> length('from (values') then raise exception '113: double_known isn''t the shape it was written for'; end if;
  execute replace(def, 'from (values', ln);
end $k$;

-- ── what a box holds, as text, tidied the way a save tidies it, so "720000" and 720000, or a line break kept as a space, are never two versions ──
create function public.keep_text(p_key text, p_value text) returns text language sql immutable set search_path to 'public' as $function$
  select case when p_key like '%suburbs' then coalesce((select string_agg(btrim(x), ', ' order by n) from regexp_split_to_table(regexp_replace(coalesce(p_value, ''), '[[:cntrl:]]', ' ', 'g'), ',') with ordinality u(x, n) where btrim(x) <> ''), '')
    else btrim(regexp_replace(coalesce(p_value, ''), '[[:cntrl:]]', ' ', 'g')) end
$function$;

-- the boxes another device has changed since he began on them (p_was), with its words; null when there are none. A box the page doesn't have is refused
create function public.keep_stale(p_now jsonb, p jsonb, p_was jsonb) returns jsonb language plpgsql immutable set search_path to 'public' as $function$
declare k text; o jsonb := '{}';
begin
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb then raise exception 'Nothing to save'; end if;
  if jsonb_typeof(p_was) is distinct from 'object' then raise exception 'Say what was there before'; end if;
  for k in select jsonb_object_keys(p) loop
    if not p_now ? k or jsonb_typeof(p->k) not in ('string', 'number', 'null') then raise exception 'Nothing to save'; end if;
    -- a figure that isn't one is refused: a want's own save would leave the box empty
    if k ~ '^(want|sell|buy)_price_' and btrim(coalesce(p->>k, '')) !~ '^[0-9]{0,9}$' then raise exception 'Type the price as a number, like 700000'; end if;
    if k ~ '^(want|sell|buy)_bedrooms_min$' and btrim(coalesce(p->>k, '')) !~ '^[0-9]{0,2}$' then raise exception 'Type bedrooms as a number, like 3'; end if;
    if public.keep_text(k, p_now->>k) <> public.keep_text(k, p_was->>k) and public.keep_text(k, p_now->>k) <> public.keep_text(k, p->>k) then o := o || jsonb_build_object(k, p_now->>k); end if;
  end loop;
  return nullif(o, '{}'::jsonb);
end $function$;

-- of p, only the boxes that differ from what is there
create function public.keep_changed(p_now jsonb, p jsonb) returns jsonb language sql immutable set search_path to 'public' as $function$
  select coalesce(jsonb_object_agg(e.key, coalesce(p->>e.key, '')), '{}'::jsonb) from jsonb_each(p) e where btrim(coalesce(p_now->>e.key, '')) <> btrim(coalesce(p->>e.key, ''))
$function$;

-- a want, a box at a time; and the whole want again, with the boxes that changed put in (a want is saved whole)
create function public.keep_wants(p_x text, w public.crm_profiles) returns jsonb language sql immutable set search_path to 'public' as $function$
  select jsonb_build_object(p_x || 'motivation', coalesce(w.motivation, ''), p_x || 'timeframe', coalesce(w.timeframe, ''), p_x || 'price_expectation', coalesce(trim_scale(w.price_expectation)::text, ''),
    p_x || 'price_min', coalesce(trim_scale(w.price_min)::text, ''), p_x || 'price_max', coalesce(trim_scale(w.price_max)::text, ''), p_x || 'suburbs', coalesce(array_to_string(w.suburbs, ', '), ''),
    p_x || 'bedrooms_min', coalesce(w.bedrooms_min::text, ''), p_x || 'note', coalesce(nullif(w.criteria->>'note', ''), w.notes, ''))
$function$;
create function public.keep_wanted(p_x text, p_now jsonb, p jsonb) returns jsonb language sql immutable set search_path to 'public' as $function$
  select coalesce(jsonb_object_agg(substr(e.key, length(p_x) + 1), case when e.key = p_x || 'suburbs' then to_jsonb(array(select btrim(x) from regexp_split_to_table(e.value, ',') with ordinality u(x, n) where btrim(x) <> '' order by n)) else to_jsonb(e.value) end), '{}'::jsonb)
    from jsonb_each_text(p_now || (select coalesce(jsonb_object_agg(z.key, coalesce(z.value, '')), '{}'::jsonb) from jsonb_each_text(p) z)) e where left(e.key, length(p_x)) = p_x
$function$;

-- ── a lead's sighting, and what they want ──
create function public.keep_lead_now(p_lead uuid) returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('place', l.place, 'came_from', l.came_from, 'link', l.link, 'told_by', l.told_by, 'said', l.said, 'notes', l.notes) || public.keep_wants('want_', (select w from public.crm_profiles w where w.lead_id = l.id)) from public.leads l where l.id = p_lead
$function$;
create function public.agent_lead_keep(p_id uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare i uuid; cur jsonb; st jsonb; own jsonb; w jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select id into i from public.leads where id = p_id for update;   -- held first, as agent_lead_save and agent_lead_want do
  if i is null then raise exception 'Lead not found'; end if;
  cur := public.keep_lead_now(i);
  st := public.keep_stale(cur, p, p_was);
  if st is not null then return jsonb_build_object('ok', false, 'stale', st); end if;
  p := public.keep_changed(cur, p);
  select coalesce(jsonb_object_agg(key, value) filter (where key not like 'want\_%'), '{}'::jsonb), coalesce(jsonb_object_agg(key, value) filter (where key like 'want\_%'), '{}'::jsonb) into own, w from jsonb_each(p);
  if own <> '{}'::jsonb then perform public.agent_lead_save(i, own); end if;
  if w <> '{}'::jsonb and exists (select 1 from jsonb_each_text(cur) e where e.key ~ '^want_(price_|bedrooms_min$)' and not w ? e.key and e.value !~ case when e.key like '%bedrooms%' then '^[0-9]{0,2}$' else '^[0-9]{0,9}$' end) then
    raise exception 'Type the price as a number, like 700000'; end if;   -- (a want is saved whole, and agent_lead_want would empty a figure it doesn't take: he puts it right first)
  if w <> '{}'::jsonb then perform public.agent_lead_want(i, public.keep_wanted('want_', cur, w)); end if;
  return jsonb_build_object('ok', true, 'now', public.keep_lead_now(i));
end $function$;

-- ── a person's notes, and what they want ──
-- the line in their history for a visit that has ended, dated when its last word was kept. Nothing when it ended where it began
create function public.keep_visit_line(v public.crm_keep_visits) returns void language plpgsql security definer set search_path to 'public' as $function$
begin
  -- taken off the list first: if another save has just written this one, it is gone and there is nothing to write
  delete from public.crm_keep_visits x where x.contact_id = v.contact_id and x.visit = v.visit and x.what = v.what returning x.* into v;
  if not found then return; end if;
  if v.last is distinct from v.was and exists (select 1 from public.crm_contacts where id = v.contact_id) then
    insert into public.crm_contact_changes (contact_id, at, by, what, target, label, before, after)
    values (v.contact_id, v.last_at, v.writer, case when v.what = 'notes' then 'notes' else 'want' end, v.target,
      case when v.what = 'notes' then case when v.was->>'notes' is null then 'Notes added' when v.last->>'notes' is null then 'Notes cleared' else 'Notes changed' end
        else case when v.what = 'seller' then 'What they want (selling) ' else 'What they want (buying) ' end || case when v.was = '{}'::jsonb then 'added' else 'changed' end end, v.was, v.last);
  end if;
end $function$;
-- something kept in this visit. If someone else changed it part way (another page, or Claude), this visit's line is written up to there and it begins again
create function public.keep_visit_put(p_contact uuid, p_visit text, p_what text, p_target uuid, p_before jsonb, p_after jsonb) returns void language plpgsql security definer set search_path to 'public' as $function$
declare v public.crm_keep_visits;
begin
  if p_after is not distinct from p_before then return; end if;
  select * into v from public.crm_keep_visits x where x.contact_id = p_contact and x.visit = p_visit and x.what = p_what for update;
  if found and (v.last is distinct from p_before or exists (select 1 from public.crm_contact_changes h where h.contact_id = p_contact and h.at > v.last_at
      and h.what = case when p_what = 'notes' then 'notes' else 'want' end and (p_what = 'notes' or h.target = v.target))) then perform public.keep_visit_line(v); end if;   -- (changed and put back again is changed too)
  insert into public.crm_keep_visits as x (contact_id, visit, what, target, was, last, writer) values (p_contact, p_visit, p_what, p_target, p_before, p_after, left(coalesce(auth.jwt()->>'email', ''), 254))
  on conflict (contact_id, visit, what) do update set last = excluded.last, last_at = clock_timestamp(), target = excluded.target, writer = excluded.writer;
end $function$;
-- the other visits to this person: one still under way goes on in this one (two devices in turn are one line, not a line a turn), one that has ended is
-- written
create function public.keep_visits_end(p_contact uuid, p_visit text) returns void language plpgsql security definer set search_path to 'public' as $function$
declare v public.crm_keep_visits; old timestamptz := clock_timestamp() - interval '30 minutes';
begin
  for v in select * from public.crm_keep_visits y where y.contact_id = p_contact and y.visit <> p_visit order by y.last_at loop
    if v.last_at > old and v.writer = left(coalesce(auth.jwt()->>'email', ''), 254) and not exists (select 1 from public.crm_keep_visits z where z.contact_id = v.contact_id and z.visit = p_visit and z.what = v.what) then
      update public.crm_keep_visits z set visit = p_visit where z.contact_id = v.contact_id and z.visit = v.visit and z.what = v.what;
    else perform public.keep_visit_line(v); end if;
  end loop;
end $function$;
-- and any visit to anyone that was cut short. The last thing a save does, and it waits for nobody: one that is busy is left for the next time
create function public.keep_visits_old() returns void language plpgsql security definer set search_path to 'public' as $function$
declare v public.crm_keep_visits;
begin
  for v in select * from public.crm_keep_visits y where y.last_at <= clock_timestamp() - interval '30 minutes' order by y.last_at limit 20 for update skip locked loop
    perform 1 from public.crm_contacts c where c.id = v.contact_id for key share skip locked;
    if found or not exists (select 1 from public.crm_contacts c where c.id = v.contact_id) then perform public.keep_visit_line(v); end if;   -- (a person taken off the records since has no history to add to: only the visit goes)
  end loop;
end $function$;
create function public.keep_person_want(p_contact uuid, p_type text) returns public.crm_profiles language sql stable security definer set search_path to 'public' as $function$
  select w from public.crm_profiles w where w.contact_id = p_contact and w.profile_type = p_type and w.source = 'lead' and w.lead_id is null order by w.created_at limit 1
$function$;
create function public.keep_person_now(p_contact uuid) returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('notes', coalesce(c.notes, '')) || public.keep_wants('sell_', public.keep_person_want(c.id, 'seller')) || public.keep_wants('buy_', public.keep_person_want(c.id, 'buyer')) from public.crm_contacts c where c.id = p_contact
$function$;
create function public.agent_person_keep(p_contact uuid, p jsonb, p_was jsonb, p_visit text) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare c public.crm_contacts; cur jsonb; st jsonb; t text; x text; w jsonb; pid uuid; wb jsonb; sub text[]; nt text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_visit, '')) not between 1 and 64 then raise exception 'Nothing to save'; end if;
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  perform public.contact_take(c.id, false);   -- the person and their own wants, without waiting, as agent_contact_save does
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  cur := public.keep_person_now(c.id);
  st := public.keep_stale(cur, p, p_was);
  if st is not null then return jsonb_build_object('ok', false, 'stale', st); end if;
  p := public.keep_changed(cur, p);
  if p <> '{}'::jsonb then perform public.keep_visits_end(c.id, p_visit); end if;
  if p ? 'notes' then   -- agent_contact_save's own rule: notes a join made longer than the limit can be saved again or shortened, never grown
    nt := btrim(regexp_replace(p->>'notes', '[[:cntrl:]]', ' ', 'g'));
    if length(nt) > 20000 and length(nt) > length(coalesce(c.notes, '')) then nt := public.lead_text(p, 'notes', 20000); end if;
    update public.crm_contacts set notes = nullif(nt, '') where id = c.id;
    perform public.keep_visit_put(c.id, p_visit, 'notes', null, jsonb_build_object('notes', c.notes), jsonb_build_object('notes', nullif(nt, '')));
  end if;
  foreach t in array array['seller', 'buyer'] loop
    x := case when t = 'seller' then 'sell_' else 'buy_' end;
    if not exists (select 1 from jsonb_object_keys(p) k where left(k, length(x)) = x) then continue; end if;
    w := public.keep_wanted(x, cur, p);
    select array_agg(btrim(y)) into sub from jsonb_array_elements_text(w->'suburbs') y;
    if coalesce(array_length(sub, 1), 0) > 30 then raise exception 'Too many areas'; end if;
    pid := (public.keep_person_want(c.id, t)).id; wb := case when pid is null then '{}'::jsonb else public.contact_want_state(pid) end;
    if pid is null then insert into public.crm_profiles (contact_id, profile_type, source, property_id) values (c.id, t, 'lead', null) returning id into pid; end if;
    update public.crm_profiles q set   -- agent_contact_save's own rules (072), but a figure already there that they don't take (cents, say) is left as it is, not emptied
      motivation = case when t = 'seller' then nullif(public.lead_text(w, 'motivation', 1000), '') end,
      timeframe = case when t = 'seller' then nullif(public.lead_text(w, 'timeframe', 200), '') end,
      price_expectation = case when t <> 'seller' or coalesce(w->>'price_expectation', '') = '' then null when w->>'price_expectation' ~ '^[0-9]{1,9}$' then (w->>'price_expectation')::numeric else q.price_expectation end,
      price_min = case when t <> 'buyer' or coalesce(w->>'price_min', '') = '' then null when w->>'price_min' ~ '^[0-9]{1,9}$' then (w->>'price_min')::numeric else q.price_min end,
      price_max = case when t <> 'buyer' or coalesce(w->>'price_max', '') = '' then null when w->>'price_max' ~ '^[0-9]{1,9}$' then (w->>'price_max')::numeric else q.price_max end,
      bedrooms_min = case when t <> 'buyer' or coalesce(w->>'bedrooms_min', '') = '' then null when w->>'bedrooms_min' ~ '^[0-9]{1,2}$' then (w->>'bedrooms_min')::int else q.bedrooms_min end,
      suburbs = case when t = 'buyer' then coalesce(sub, '{}') else '{}' end,
      criteria = case when t = 'buyer' then jsonb_build_object('note', public.lead_text(w, 'note', 2000)) else '{}'::jsonb end,
      notes = case when t = 'seller' then nullif(public.lead_text(w, 'note', 2000), '') end,
      property_id = null
    where q.id = pid;
    perform public.keep_visit_put(c.id, p_visit, t, pid, wb, public.contact_want_state(pid));
  end loop;
  perform public.keep_visits_old();
  return jsonb_build_object('ok', true, 'now', public.keep_person_now(c.id));
end $function$;
-- he has left the page: the visit's line is written
create function public.agent_person_keep_done(p_contact uuid, p_visit text) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v public.crm_keep_visits;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform public.contact_take(p_contact, false);
  for v in select * from public.crm_keep_visits y where y.contact_id = p_contact and y.visit = p_visit order by y.last_at loop perform public.keep_visit_line(v); end loop;
  perform public.keep_visits_old();
  return jsonb_build_object('ok', true);
end $function$;

-- ── a home's facts: each is one entry on the profile, and the file's own copy with it ──
create function public.keep_home_now(p_property uuid) returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('title_ref', coalesce(h.title_ref, ''), 'owners_on_title', coalesce(h.owners_on_title, '')) || (select jsonb_object_agg(k, coalesce(h.description->>k, '')) from unnest(array['pType', 'pBed', 'pBath', 'pFloor', 'pLand', 'pYear', 'pBuild', 'pPark', 'pHeat']) k) from public.properties h where h.id = p_property
$function$;
create function public.agent_profile_keep(p_property uuid, p jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare i uuid; cur jsonb; st jsonb; e record; t text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select id into i from public.properties where id = p_property for update;
  if i is null then raise exception 'Property not found'; end if;
  if public.property_is_removed(i) then raise exception 'That address is a property file in Removed'; end if;
  cur := public.keep_home_now(i);
  st := public.keep_stale(cur, p, p_was);
  if st is not null then return jsonb_build_object('ok', false, 'stale', st); end if;
  for e in select key, value from jsonb_each_text(public.keep_changed(cur, p)) order by key loop
    t := btrim(e.value); if length(t) > 5000 then raise exception 'Too long'; end if;
    if e.key = 'owners_on_title' then update public.properties set owners_on_title = nullif(t, '') where id = i;   -- not a profile fact: the file's own
    else perform public.agent_profile_set(i, e.key, case when t = '' then null else to_jsonb(t) end); end if;
  end loop;
  return jsonb_build_object('ok', true, 'now', public.keep_home_now(i));
end $function$;

-- ── the long pages: only from the record as the page last saw it ──
create function public.agent_appraisal_keep(p_id uuid, p_seen timestamptz, p_setup jsonb, p_fields jsonb, p_sections jsonb, p_title text, p_prepared_for text, p_private_notes text) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare s text; u timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select status, updated_at into s, u from public.appraisal_views where id = p_id for update;
  if found and s <> 'sent' and u is distinct from p_seen then return jsonb_build_object('ok', false, 'moved', true); end if;
  return jsonb_build_object('ok', true, 'row', public.agent_appraisal_save(p_id, p_setup, p_fields, p_sections, p_title, p_prepared_for, p_private_notes, null));   -- (not there, or sent: it says so)
end $function$;
create function public.agent_appraisal_template_keep(p_id uuid, p_seen timestamptz, p_name text, p_suburbs text[], p_setup jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare a timestamptz; u timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_id is null then raise exception 'Template not found'; end if;   -- (with no id, agent_appraisal_template_save would make a new one)
  select archived_at, updated_at into a, u from public.appraisal_templates where id = p_id for update;
  if found and a is null and u is distinct from p_seen then return jsonb_build_object('ok', false, 'moved', true); end if;
  return jsonb_build_object('ok', true, 'row', public.agent_appraisal_template_save(p_id, p_name, p_suburbs, p_setup));
end $function$;
-- a draft agreement's terms and answers, while only he can see it. Never its address or its people
create function public.agent_agreement_keep(p_id uuid, p_seen timestamptz, p_config jsonb, p_answers jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare g public.agreements;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into g from public.agreements where id = p_id for update;
  if g.id is null then raise exception 'Agreement not found'; end if;
  if g.status <> 'draft' or exists (select 1 from public.agreement_people where agreement_id = g.id and signed_at is not null) or exists (select 1 from public.lawyer_links where agreement_id = g.id) then
    raise exception 'Someone else can see this agreement now, so it changes only when you save it'; end if;
  if jsonb_typeof(p_config) is distinct from 'object' or jsonb_typeof(p_answers) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if length(p_config::text) + length(p_answers::text) > 500000 then raise exception 'Too much to save at once'; end if;
  if g.updated_at is distinct from p_seen then return jsonb_build_object('ok', false, 'moved', true); end if;
  if g.config is distinct from p_config or g.answers is distinct from p_answers then update public.agreements set config = p_config, answers = p_answers where id = g.id returning * into g; end if;
  return jsonb_build_object('ok', true, 'row', to_jsonb(g));
end $function$;

-- ── who may call them: Tim, signed in, for agent_...; nobody from outside for the rest ──
do $grants$
declare r record;
begin
  for r in select p.oid::regprocedure as sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('keep_text', 'keep_stale', 'keep_changed', 'keep_wants', 'keep_wanted', 'keep_lead_now', 'agent_lead_keep', 'keep_visit_line', 'keep_visit_put', 'keep_visits_end', 'keep_visits_old',
      'keep_person_want', 'keep_person_now', 'agent_person_keep', 'agent_person_keep_done', 'keep_home_now', 'agent_profile_keep', 'agent_appraisal_keep', 'agent_appraisal_template_keep', 'agent_agreement_keep') loop
    execute format('revoke all on function %s from public, anon, authenticated', r.sig);
    if r.proname like 'agent\_%' then execute format('grant execute on function %s to authenticated', r.sig); end if;
  end loop;
end $grants$;
