-- 069: the Dunedin Sales Report follow-up (onboarding/SALES-REPORT-PLAN.md, "Follow-up (19 Dec 2026)"). Tim's answers "1 yes 2 yes 3 yes
-- 4 yes" (18 December 2026, 7:42pm, and 19 December 2026, 12:41pm) to the storyboard of 18 December, and "build it" (19 December,
-- 12:37pm). Written and tested on the local stand-in only; NOT applied. Additive: new columns on report_signups (068), new functions,
-- five new triggers (report_trail_start, _next, _stop, _tidy and _mine), and one function replaced from its live body with fields added
-- (agent_report_signups, marked 069). Nothing is dropped. No new table. The public report page, the door (fn/sales_report.ts) and every
-- report_public_* function are unchanged.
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
--                            with no open step, no trail before and no other sign-up on it (third review: a reused lead never starts
--                            again, even when Tim's words replaced its trail step): "Call <first name>", due in a day. It runs inside
--                            068's join, so inside its nowait retry block: the lead is the join's own (new, or held nowait), as is the
--                            person; a place held by someone else is left off the step (taken nowait, as report_trail_next does).
--        report_trail_next   (deferred to the end of Tim's own transaction) when a trail step is ticked done: the next, "Week check:
--                            call <first name>" due 7 days after the sign-up, then "Month check: call <first name>" due 30 days
--                            after; never sooner than 3 days after the last one was ticked (a call made late is not followed by
--                            another call due at once). Only while the lead is open, not a file, not connected and has no open
--                            step (so Tim's own new step in the same tap wins, and a second open step is never made).
--        report_trail_stop   (deferred to the end of the transaction) when a lead is closed, made a file or connected ("I've
--                            connected"): its open trail step is ticked done, so the trail stops. Reopening does not start it again.
--        report_trail_tidy   (deferred) a transaction that changed an open trail step (a "Same person" join moving it to the kept
--                            record, say) ticks it done when it ends if its lead is by then closed, a file or connected.
--        report_trail_mine   (third review) a trail step whose words Tim changes (the lead page's Next step editor, agent_lead_step)
--                            becomes a step of his own (source 'lead', as agent_lead_step gives a new step): "I've connected" and
--                            closing leave it open, and ticking it makes no "Week check". Moving only its day keeps it the trail's.
--        report_trail_sweep  (third review) the safety net for the two narrow cases in "Locks" below: run by every later trail tick and
--                            every later stop, it ticks done any open trail step on a lead closed, a file or connected that no one
--                            holds (skip locked: it never waits).
--        the sign-ups already opened before 069 (their leads open, not a file, not connected, with no open step and no trail):
--                            their first step, "Call <first name>" due in a day, made once here, exactly as report_trail_start would.
--      068's "Ask Tim to call me" finds the trail's open step and brings it forward (its own rule: one open step per lead).
--   6. agent_report_signups (068) also answers the Relab fields and Lives in.
--
-- Locks: agent_report_relab_tick changes leads, people links and owner links, so it follows 068's report_public_more rule: every row it
-- will change (the sign-up, the lead, its lead_people, their person_links rows, its open step, the sign-up's own person and the records
-- a "Same person" join kept, the lead's person and place held against removal, and lead_property_for's address lock) is taken in one
-- begin ... exception when lock_not_available block, each nowait; if any is held it lets go of all, pauses (0.05 to 0.4 s, jittered)
-- and tries again, 8 tries, then answers busy with nothing kept. What it chooses (the sign-up's state, the person, the lead's shape) is
-- read inside the block, after the locks. agent_report_relab_fill writes only the sign-up row (it may wait there briefly for a visitor's
-- steps, which hold it at most about 2.4 s while they try).
-- The trail triggers never wait for a lock (second review: not every function that holds a step takes its lead first; the live
-- "Same person" join, lead_person_join, holds the duplicate's and the kept person's records and then moves every step that names the
-- duplicate, on any lead, without taking those leads). So:
--   report_trail_start runs inside 068's join, on the join's own new lead and person (held nowait there), with no place yet.
--   report_trail_stop runs when the transaction ends (after "I've connected" has waited for the person's record, say) and takes the
--     open trail step without waiting; if another transaction holds it, it lets go, pauses (0.05 to 0.4 s) and tries again, 8 tries,
--     then leaves it. The only transaction that can keep holding that step then is one that changed it (every other function that
--     takes a step also takes its lead, which is held here: agent_lead_step and agent_lead_use_record wait for the lead first; 068's
--     visitor steps and 069's tick take both nowait and let go at once), and report_trail_tidy, deferred to that
--     transaction's end, ticks it done there if the lead is by then closed, a file or connected.
--     (third review) That covers nearly every case, not all. Two narrow ones can leave a closed, file or connected lead with its trail
--     step open: a transaction that holds the step for longer than the stop's tries (about 2 s) and then rolls back (its tidy never
--     runs); or one whose tidy ran just before the stop's transaction committed (the tidy still read the lead as open) while the
--     stop's tries had already run out. The safety net, report_trail_sweep, run by every later trail tick (report_trail_next) and every
--     later stop, ticks done any open trail step on a lead closed, a file or connected, taking only the steps no one holds (skip
--     locked: it never waits). Until then such a step shows on Needs you as any due step does; ticking it there makes nothing more
--     (the lead is not open).
--   report_trail_next takes the new step's lead, person and place without waiting before it makes the step: a person or place held
--     by someone else (a "Same person" join, say) is left off the step (the step stays on the lead); a lead held by someone else
--     (never from Tim's lead screens, which hold it) means no next step.
--   report_trail_tidy changes only a row its own transaction already holds.
--   report_trail_mine only rewrites the row being updated, before it is written (no lock of its own).
--   report_trail_sweep takes only open trail steps no one holds (for no key update skip locked); ticking a step done changes no key,
--     so it takes nothing on the lead, person or place.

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
-- (third review) a suburb name as a key: lower case, punctuation as spaces, Mount as Mt ("Mount Cargill" and the library's "Mt Cargill"
-- are one place)
create function public.report_sub_key(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(regexp_replace(lower(coalesce(t, '')), '[^a-z0-9]+', ' ', 'g'), '\mmount\M', 'mt', 'g'))
$$;
-- (third review) the Sales library's suburbs (market_sales.suburb, about a hundred names), read once: {key: the name in the report's
-- spelling}, each name keyed as written and in the report's spelling ("St Kilda" and "Saint Kilda" both give "Saint Kilda"; the
-- first name in order when two share a key). A function that looks at many sign-ups reads this once and hands it to each.
create function public.report_suburb_lib() returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_object_agg(x.k, x.nm), '{}'::jsonb) from (
    select distinct on (v.k) v.k, public.report_suburb(d.s) nm
      from (select distinct m.suburb s from public.market_sales m where m.suburb is not null) d
      cross join lateral (values (public.report_sub_key(d.s)), (public.report_sub_key(public.report_suburb(d.s)))) v(k)
     where v.k <> '' order by v.k, d.s) x
$$;
-- (third review) a suburb name in the report's spelling, and in the library's own spelling when the library has it (Mount or Mt as the
-- library writes it, its capitals); else as typed
create function public.report_lib_name(t text, lib jsonb) returns text language sql immutable set search_path = public as $$
  select coalesce(lib->>public.report_sub_key(public.report_suburb(t)), public.report_suburb(t))
$$;
-- the suburb of an address as typed, in the report's one spelling (report_suburb: "St Clair" is "Saint Clair"); '' when there is none.
-- (second review) 1. The last part after a comma (never the first) that is a place name once a postcode at its end is taken off,
-- skipping a part that is the city, the region or the country (Dunedin, Dunedin City, Otago, South Island, New Zealand, NZ, Aotearoa):
-- so "12 Sample Street, Saint Clair", "12 Sample Street, Mosgiel, Dunedin", "..., Waverley, Dunedin, New Zealand" and
-- "12 Sample St, Mosgiel 9024" give Saint Clair, Mosgiel, Waverley and Mosgiel. (third review) A city, region or country word at the
-- end of the part is taken off too ("Mosgiel NZ", "Saint Clair Dunedin 9012"), but never the Dunedin of North, South, East, West or
-- Central Dunedin; "Dunedin North" stays as typed. The name is then given in the Sales library's own spelling when it is there
-- (report_lib_name: "Mount Cargill" is the library's "Mt Cargill"). 2. When no part fits ("12 sample street mosgiel"), the end of the
-- address, with any city, region, country or postcode at its end taken off or not, against the suburbs of the Sales library (as
-- written there or in the report's spelling, Mount as Mt); the longest that fits wins (South Dunedin before Dunedin). Bounded: the
-- first 300 characters only, and the library read at most once (report_suburb_lib), or not at all when the caller hands it in (lib).
create function public.report_addr_suburb(p text, lib jsonb default null) returns text language plpgsql stable set search_path = public as $$
declare a text := left(coalesce(p, ''), 300); r record; n text; m text; k text; w text[]; v text; best text; bl int := 0;
  ign constant text := '^(dunedin|dunedin city|otago|south island|new zealand|nz|aotearoa)$';
begin
  for r in select btrim(u.x) x, u.o from unnest(string_to_array(a, ',')) with ordinality as u(x, o) where u.o > 1 order by u.o desc loop
    n := btrim(regexp_replace(r.x, '\s+', ' ', 'g'));
    loop
      m := btrim(regexp_replace(n, '\s*\m([0-9]{4}|dunedin city|otago|south island|new zealand|nz|aotearoa)$', '', 'i'));
      if m = n and n ~* '\s\mdunedin$' and n !~* '^(north|south|east|west|central)\s+dunedin$' then m := btrim(regexp_replace(n, '\s+dunedin$', '', 'i')); end if;
      exit when m = n;
      n := m;
    end loop;
    if n ~ '[[:alpha:]]{2}' and n !~ '[0-9]' and lower(n) !~ ign then
      return public.report_lib_name(left(n, 60), coalesce(lib, public.report_suburb_lib()));
    end if;
  end loop;
  lib := coalesce(lib, public.report_suburb_lib());
  n := public.report_sub_key(a);
  k := btrim(regexp_replace(' ' || n, '(\s(dunedin city|dunedin|otago|south island|new zealand|nz|aotearoa|[0-9]{4}))+$', ''));
  -- the longest run of words at the end (at most 6) that is a library suburb
  foreach v in array array[n, k] loop
    w := string_to_array(v, ' ');
    for i in greatest(1, coalesce(array_length(w, 1), 0) - 5) .. coalesce(array_length(w, 1), 0) loop
      m := array_to_string(w[i:], ' ');
      if lib ? m and m !~ ign and (length(m) > bl or (length(m) = bl and lib->>m < best)) then best := lib->>m; bl := length(m); end if;
    end loop;
  end loop;
  return coalesce(best, '');
end $$;
-- (second review) an address as a key for "is this the same home": lower case, punctuation and spaces gone, street types in one form
-- (Street and St, Road and Rd, Avenue and Ave, Place and Pl, Crescent and Cres, Terrace and Tce, Drive and Dr, Lane and Ln, Court
-- and Ct, Highway and Hwy, Close, Grove, Parade, Square, Boulevard, Esplanade, Mount; Saint and St), Flat or Unit dropped, and a
-- city, region, country or postcode at the end taken off. So "12 Sample Street, Mosgiel" and "12 Sample St, Mosgiel" are one home.
-- (third review) Two number groups keep a mark between them (a flat and its street number), so "1/2 Sample St" and "12 Sample St",
-- or "Flat 21, 2 Sample St" and "2/12 Sample St", stay different homes; "Flat 2, 12 Sample Rd" and "2/12 Sample Road" are one.
create function public.report_addr_key(p text) returns text language plpgsql immutable set search_path = public as $$
declare a text := ' ' || btrim(regexp_replace(lower(left(coalesce(p, ''), 300)), '[^a-z0-9]+', ' ', 'g')) || ' '; w text[];
begin
  foreach w slice 1 in array array[['street', 'st'], ['saint', 'st'], ['road', 'rd'], ['avenue', 'ave'], ['av', 'ave'], ['place', 'pl'], ['crescent', 'cres'],
      ['cr', 'cres'], ['terrace', 'tce'], ['terr', 'tce'], ['drive', 'dr'], ['lane', 'ln'], ['court', 'ct'], ['highway', 'hwy'], ['close', 'cl'], ['grove', 'gr'],
      ['parade', 'pde'], ['square', 'sq'], ['boulevard', 'blvd'], ['esplanade', 'esp'], ['mount', 'mt'], ['flat', ''], ['unit', ''], ['apartment', ''], ['apt', '']] loop
    a := regexp_replace(a, '\m' || w[1] || '\M', w[2], 'g');
  end loop;
  a := regexp_replace(a, '(\s+(dunedin city|dunedin|otago|south island|new zealand|nz|aotearoa|[0-9]{4}))+\s*$', '');
  a := regexp_replace(a, '([0-9][a-z]?)\s+(?=[0-9])', '\1/', 'g');
  return replace(a, ' ', '');
end $$;
-- where they live, for Tim: {source, address, suburb, other}. source: typed (the address they gave on the report wins), relab (the home
-- Tim ticked), none (Relab found nothing, or Tim ticked "None of these", and no address typed), tick (finds wait for Tim's tick), wait
-- (waiting for Relab), off (never opened, so never looked up). other: the ticked Relab home when it differs from the typed address
-- (second review: compared as report_addr_key, with or without Relab's suburb, so "12 Sample Street, Mosgiel" typed and Relab's
-- "12 Sample St", Mosgiel are the same home). (third review) The suburb in the library's own spelling (report_lib_name), Relab's
-- too; lib is the library read once by a caller looking at many sign-ups (null: read here, at most once).
create function public.report_lives_in(s public.report_signups, lib jsonb default null) returns jsonb language sql stable set search_path = public as $$
  select case
    when s.address <> '' then jsonb_build_object('source', 'typed', 'address', s.address, 'suburb', public.report_addr_suburb(s.address, lib),
      'other', case when f.a is not null and public.report_addr_key(s.address) not in (public.report_addr_key(f.a), public.report_addr_key(s.relab_finds->s.relab_pick->>'address')) then f.a end)
    when f.a is not null then jsonb_build_object('source', 'relab', 'address', f.a, 'suburb', case when f.sb = '' then '' else public.report_lib_name(f.sb, coalesce(lib, public.report_suburb_lib())) end)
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
      'suburb', public.report_addr_suburb(w.address, (select public.report_suburb_lib())), 'looked_at', to_jsonb(w.suburbs_viewed)) order by w.opened_at, w.id), '[]'::jsonb)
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
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'lead_id', s.lead_id, 'first_name', s.first_name, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())),
      'looked_at', to_jsonb(s.suburbs_viewed), 'open_count', s.open_count) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id is not null);
end $$;
-- "Where people look from": sign-ups of the last 90 days that were opened, each lives-in suburb ("Unknown" when not known) to each
-- suburb looked at, counted, with who (name as typed and their lead). Most first, at most 30 lines.
create function public.agent_report_moves() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('from', m.fr, 'to', m.tt, 'n', m.n, 'who', m.who) order by m.n desc, m.fr, m.tt), '[]'::jsonb)
    from (with q as materialized (   -- (third review) Lives in once per sign-up, the library read once
            select coalesce(nullif(public.report_lives_in(s, (select public.report_suburb_lib()))->>'suburb', ''), 'Unknown') fr, s.suburbs_viewed sv, s.lead_id,
                   s.first_name || ' ' || s.last_name nm
              from public.report_signups s where s.opened_at is not null and s.created_at >= now() - interval '90 days' and cardinality(s.suburbs_viewed) > 0)
          select p.fr, p.tt, count(*) n, jsonb_agg(jsonb_build_object('lead_id', p.lead_id, 'name', p.nm) order by p.nm) who
            from (select q.fr, v.tt, q.lead_id, q.nm from q cross join lateral unnest(q.sv) as v(tt)) p
           group by p.fr, p.tt order by count(*) desc, p.fr, p.tt limit 30) m);
end $$;

-- ═══════════════ 5. the follow-up trail (reminders as the lead's one open step; never emails) ═══════════════
-- (third review) the safety net: any open trail step on a lead closed, a file or connected is ticked done, taking only the steps no one
-- holds (skip locked: never a wait; a step held now is left for the next sweep). Ticking a step done changes no key, so nothing on the
-- lead, person or place is taken. Run by report_trail_next and report_trail_stop at the end of the transaction that set them off:
-- usually Tim's own taps, but also a visitor's first open of the report or "Same person" when either marks a lead connected
-- (lead_stamp_connected). It never waits, so that is harmless.
create function public.report_trail_sweep() returns void language plpgsql security definer set search_path = public as $$
begin
  update public.crm_tasks set done_at = now() where id in (select t.id from public.crm_tasks t join public.leads l on l.id = t.lead_id
    where t.done_at is null and t.source like 'report\_trail:%' and (l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null)
    for no key update of t skip locked);
end $$;

-- the first step, when the first open joins a lead (068's report_signup_join sets report_signups.lead_id, inside its retry block, on a
-- lead it made or holds): "Call <first name>", due in a day, only on a lead open, not a file, not connected, with no open step and no
-- trail before (a reused lead never starts again). (third review) Nor when another sign-up is already on the lead: a trail step whose
-- words Tim changed is his own step (report_trail_mine), so "no trail before" alone would let a reused lead start again. The lead's
-- place, if it has one, is taken without waiting (as report_trail_next does): held by someone else, it is left off the step.
create function public.report_trail_start() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads; pid uuid;
begin
  select * into l from public.leads where id = new.lead_id;
  if l.id is null or l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null or coalesce(l.came_from, '') not like 'Dunedin sales report%' then return null; end if;
  if exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%'))
     or exists (select 1 from public.report_signups x where x.lead_id = l.id and x.id <> new.id) then return null; end if;
  pid := l.property_id;
  if pid is not null then
    begin perform 1 from public.properties where id = pid for key share nowait; exception when lock_not_available then pid := null; end;
  end if;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
  values (left('Call ' || new.first_name, 200), now() + interval '1 day', l.contact_id, pid, 'report_trail:1', l.id);
  return null;
end $$;
create trigger report_trail_start after update of lead_id on public.report_signups for each row
  when (old.lead_id is null and new.lead_id is not null) execute function public.report_trail_start();

-- (third review) Tim's own words make it his own step: a trail step whose title is changed to anything but its own words (the lead page's
-- Next step editor and agent_lead_step edit the open step in place) gets the source agent_lead_step gives a step of his own, 'lead'. So
-- "I've connected" and closing leave it open, ticking it makes no "Week check", and the sweep never touches it. The same words again
-- (spaces and capitals aside), as when only the day is moved, keep it the trail's. It changes only the row being written (no lock).
create function public.report_trail_mine() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if lower(regexp_replace(btrim(coalesce(new.title, '')), '\s+', ' ', 'g')) <> lower(regexp_replace(btrim(coalesce(old.title, '')), '\s+', ' ', 'g')) then
    new.source := 'lead';
  end if;
  return new;
end $$;
create trigger report_trail_mine before update of title on public.crm_tasks for each row
  when (old.source like 'report\_trail:%' and new.source is not distinct from old.source and new.title is distinct from old.title)
  execute function public.report_trail_mine();

-- the next step, at the end of the transaction that ticked a trail step done: a week after the sign-up, then a month (never sooner than
-- 3 days from the tick),
-- only while the lead is open, not a file, not connected and has no open step (Tim's own new step in the same tap wins).
-- (second review) The step's lead, person and place are taken first without waiting (the step's own checks would otherwise wait for
-- them, and a "Same person" join holding the person while it waits for the ticked step would deadlock): a person or place held by
-- someone else is left off the new step (it is still the lead's step, on the lead and on Needs you); a lead held by someone else
-- (never from Tim's lead screens, which hold it) means no next step.
create function public.report_trail_next() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads; st int := nullif(split_part(new.source, ':', 2), '')::int; nx int; s public.report_signups; cid uuid; pid uuid;
begin
  perform public.report_trail_sweep();   -- (third review) the safety net (never waits)
  nx := case st when 1 then 7 when 7 then 30 end;
  if nx is null then return null; end if;
  select * into l from public.leads where id = new.lead_id;
  if l.id is null or l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null then return null; end if;
  if exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source = 'report_trail:' || nx)) then return null; end if;
  select * into s from public.report_signups where lead_id = l.id order by created_at limit 1;
  begin
    perform 1 from public.leads where id = l.id for key share nowait;
  exception when lock_not_available then return null;
  end;
  cid := l.contact_id; pid := l.property_id;
  if cid is not null then
    begin perform 1 from public.crm_contacts where id = cid for key share nowait; exception when lock_not_available then cid := null; end;
  end if;
  if pid is not null then
    begin perform 1 from public.properties where id = pid for key share nowait; exception when lock_not_available then pid := null; end;
  end if;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
  values (left(case nx when 7 then 'Week check: call ' else 'Month check: call ' end || coalesce(s.first_name, 'them'), 200),
    greatest(coalesce(s.created_at, l.created_at) + make_interval(days => nx), now() + interval '3 days'), cid, pid, 'report_trail:' || nx, l.id);
  return null;
end $$;
create constraint trigger report_trail_next after update of done_at on public.crm_tasks deferrable initially deferred for each row
  when (old.done_at is null and new.done_at is not null and new.source like 'report\_trail:%') execute function public.report_trail_next();

-- the trail stops when the lead is closed, made a file or connected ("I've connected"): its open trail step is ticked done.
-- (second review) Deferred to the end of the transaction, and never waiting: the live "Same person" join (lead_person_join) holds the
-- duplicate's and the kept person's records and then moves every step that names the duplicate, on any lead, without taking those
-- leads; "I've connected" takes the lead and then waits for the person's record. Taking the step at the update, as before, held it
-- while "I've connected" waited for the join, and the join waited for the step: a deadlock. Now, when the transaction ends (its
-- waits over), the step is taken without waiting; if another transaction holds it, this lets go, pauses (0.05 to 0.4 s, jittered)
-- and tries again, 8 tries, then leaves it for report_trail_tidy and report_trail_sweep (see the head of this file). Read again at
-- the end: a lead reopened in the same transaction keeps its step. (third review) Then the safety net, report_trail_sweep.
create function public.report_trail_stop() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  select * into l from public.leads where id = new.id;
  if l.id is null or (l.status = 'open' and l.became_file_at is null and l.connected_at is null) then return null; end if;
  for i in 1 .. 8 loop
    begin
      update public.crm_tasks set done_at = now() where id in (select t.id from public.crm_tasks t
        where t.lead_id = l.id and t.done_at is null and t.source like 'report\_trail:%' for no key update nowait);
      exit;
    exception when lock_not_available then
      if i = 8 then exit; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  perform public.report_trail_sweep();
  return null;
end $$;
create constraint trigger report_trail_stop after update of status, connected_at, became_file_at on public.leads deferrable initially deferred for each row
  when ((old.status = 'open' and new.status <> 'open') or (old.connected_at is null and new.connected_at is not null)
     or (old.became_file_at is null and new.became_file_at is not null)) execute function public.report_trail_stop();

-- (second review) a transaction that changed an open trail step (a "Same person" join moving it to the kept record, Tim moving its day)
-- ticks it done when it ends if its lead is by then closed, a file or connected: so a step that report_trail_stop found held is closed
-- by the transaction holding it. It changes only that row, which its own transaction already holds (no wait).
create function public.report_trail_tidy() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.leads l where l.id = new.lead_id and (l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null)) then
    update public.crm_tasks set done_at = now() where id = new.id and done_at is null;
  end if;
  return null;
end $$;
create constraint trigger report_trail_tidy after update on public.crm_tasks deferrable initially deferred for each row
  when (new.done_at is null and new.source like 'report\_trail:%') execute function public.report_trail_tidy();

-- (second review) the sign-ups already opened before 069 never had a first open after it, so their trail would never start: once, here,
-- each of their leads that is open, not a file, not connected, a sales report lead, with no open step and no trail step ever, gets the
-- first step exactly as report_trail_start would make it: "Call <first name>" (the first sign-up opened on it), due in a day.
insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
select left('Call ' || s.first_name, 200), now() + interval '1 day', l.contact_id, l.property_id, 'report_trail:1', l.id
  from public.leads l
  cross join lateral (select x.first_name from public.report_signups x where x.lead_id = l.id order by x.opened_at nulls last, x.created_at, x.id limit 1) s
 where l.status = 'open' and l.became_file_at is null and l.connected_at is null and coalesce(l.came_from, '') like 'Dunedin sales report%'
   and not exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%'));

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
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib()))) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id = p_lead);
end $$;

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_addr_suburb(text, jsonb), public.report_addr_key(text), public.report_lives_in(public.report_signups, jsonb), public.report_trail_start(),
  public.report_trail_next(), public.report_trail_stop(), public.report_trail_tidy(), public.report_sub_key(text), public.report_suburb_lib(),
  public.report_lib_name(text, jsonb), public.report_trail_sweep(), public.report_trail_mine() from public, anon, authenticated;
revoke all on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() from public, anon;
grant execute on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() to authenticated;
