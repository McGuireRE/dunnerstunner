-- Rollback test for migration 069 (the sales report follow-up: Waiting to open, Relab once per person, Lives in, where people look
-- from, the follow-up trail). Run with onboarding/tests/report-follow-up-rollback.js, which puts the whole migration inside the block,
-- so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no column, check, function,
-- trigger or row. Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 068 applied first (on live it is; on the local stand-in: tests/sales-report-standin.sql's chain, then 068).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local
-- stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block
-- (names Rbtest-something, emails at example.com, suburbs Rbvale, Rbhill, Rbdale, mobiles 029 9999 98xx, and three Sales library rows of
-- invented suburbs sold in 2000, so outside every window), all undone by the final raise. Applying 069 inside it takes the sign-ups
-- table's lock (new columns) and writes to leads and crm_tasks, so on live it is run at a quiet time.
-- Nothing is emailed: the emails are the edge function's, which this block never calls. It prints counts and true/false only.
-- The trail's next step is a deferred trigger (it runs when Tim's transaction ends); inside this block "set constraints all immediate"
-- makes it run at that point instead.
do $t$
declare out text := ''; v_x text; j jsonb; j2 jsonb; ok boolean; v_n int; good text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; guard_before text; trg_before text; leads_before text; tasks_before text; signups_before text; pol_before text; links_before text;
  start_n int; start_leads text;
  tka text; tkb text; tkc text; tkd text; tke text; sa uuid; sb uuid; sc uuid; sd uuid; se uuid; la uuid; lb uuid; lc uuid; ld uuid; le uuid; v_pid uuid; v_t record; v_r record;
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null then raise exception 'STOPPED: 068 is not applied here, so 069 was not run'; end if;
  -- ── before 069 ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_report_signups';
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into tasks_before from public.crm_tasks q where coalesce(q.source, '') not like 'report\_trail:%';
  -- the sign-ups already opened whose leads 069 starts the trail on, once (counted from the data here, never assumed)
  select count(*), coalesce(string_agg(l.id::text, ',' order by l.id), '') into start_n, start_leads from public.leads l
   where l.status = 'open' and l.became_file_at is null and l.connected_at is null and coalesce(l.came_from, '') like 'Dunedin sales report%'
     and exists (select 1 from public.report_signups x where x.lead_id = l.id)
     and not exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%'));
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into links_before from public.crm_property_links q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into signups_before from public.report_signups q;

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

create function public.report_addr_suburb(p text) returns text language plpgsql stable set search_path = public as $$
declare a text := left(coalesce(p, ''), 300); r record; n text; k text; best text;
  ign constant text := '^(dunedin|dunedin city|otago|new zealand|nz|aotearoa)$';
begin
  for r in select btrim(u.x) x, u.o from unnest(string_to_array(a, ',')) with ordinality as u(x, o) where u.o > 1 order by u.o desc loop
    n := btrim(regexp_replace(regexp_replace(r.x, '\s*\m[0-9]{4}$', ''), '\s+', ' ', 'g'));
    if n ~ '[[:alpha:]]{2}' and n !~ '[0-9]' and lower(n) !~ ign then return public.report_suburb(left(n, 60)); end if;
  end loop;
  n := ' ' || btrim(regexp_replace(lower(a), '[^a-z0-9]+', ' ', 'g'));
  k := regexp_replace(n, '(\s(dunedin city|dunedin|otago|new zealand|nz|aotearoa|[0-9]{4}))+$', '');
  select d.s into best
    from (select distinct m.suburb s from public.market_sales m) d
    cross join lateral (values (btrim(regexp_replace(lower(d.s), '[^a-z0-9]+', ' ', 'g'))), (btrim(regexp_replace(lower(public.report_suburb(d.s)), '[^a-z0-9]+', ' ', 'g')))) f(v)
   where f.v <> '' and f.v !~ ign and (n like ('% ' || f.v) or k like ('% ' || f.v))
   order by length(f.v) desc, d.s limit 1;
  return coalesce(public.report_suburb(best), '');
end $$;
create function public.report_addr_key(p text) returns text language plpgsql immutable set search_path = public as $$
declare a text := ' ' || btrim(regexp_replace(lower(left(coalesce(p, ''), 300)), '[^a-z0-9]+', ' ', 'g')) || ' '; w text[];
begin
  foreach w slice 1 in array array[['street', 'st'], ['saint', 'st'], ['road', 'rd'], ['avenue', 'ave'], ['av', 'ave'], ['place', 'pl'], ['crescent', 'cres'],
      ['cr', 'cres'], ['terrace', 'tce'], ['terr', 'tce'], ['drive', 'dr'], ['lane', 'ln'], ['court', 'ct'], ['highway', 'hwy'], ['close', 'cl'], ['grove', 'gr'],
      ['parade', 'pde'], ['square', 'sq'], ['boulevard', 'blvd'], ['esplanade', 'esp'], ['mount', 'mt'], ['flat', ''], ['unit', ''], ['apartment', ''], ['apt', '']] loop
    a := regexp_replace(a, '\m' || w[1] || '\M', w[2], 'g');
  end loop;
  a := regexp_replace(a, '(\s+(dunedin city|dunedin|otago|new zealand|nz|aotearoa|[0-9]{4}))+\s*$', '');
  return replace(a, ' ', '');
end $$;
create function public.report_lives_in(s public.report_signups) returns jsonb language sql stable set search_path = public as $$
  select case
    when s.address <> '' then jsonb_build_object('source', 'typed', 'address', s.address, 'suburb', public.report_addr_suburb(s.address),
      'other', case when f.a is not null and public.report_addr_key(s.address) not in (public.report_addr_key(f.a), public.report_addr_key(s.relab_finds->s.relab_pick->>'address')) then f.a end)
    when f.a is not null then jsonb_build_object('source', 'relab', 'address', f.a, 'suburb', f.sb)
    when s.relab_state = 'none' or s.relab_pick = -1 then jsonb_build_object('source', 'none')
    when s.relab_state = 'found' then jsonb_build_object('source', 'tick')
    when s.lead_id is not null then jsonb_build_object('source', 'wait')
    else jsonb_build_object('source', 'off') end
  from (select case when s.relab_pick >= 0 then concat_ws(', ', nullif(s.relab_finds->s.relab_pick->>'address', ''), nullif(s.relab_finds->s.relab_pick->>'suburb', '')) end a,
               case when s.relab_pick >= 0 then coalesce(s.relab_finds->s.relab_pick->>'suburb', '') end sb) f
$$;

create function public.agent_report_waiting() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'created_at', s.created_at,
      'last_sent_at', s.last_sent_at, 'via', s.via, 'tag', s.tag, 'goes_at', coalesce(s.last_sent_at, s.created_at) + interval '30 days') order by s.created_at desc), '[]'::jsonb)
    from public.report_signups s where s.opened_at is null and coalesce(s.last_sent_at, s.created_at) >= now() - interval '30 days');
end $$;

create function public.agent_report_relab_waiting() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'first_name', w.first_name, 'last_name', w.last_name, 'address', w.address,
      'suburb', public.report_addr_suburb(w.address), 'looked_at', to_jsonb(w.suburbs_viewed)) order by w.opened_at, w.id), '[]'::jsonb)
    from (select s.* from public.report_signups s join public.leads l on l.id = s.lead_id
           where s.relab_state is null and s.opened_at is not null and s.dismissed_at is null and l.status = 'open' and l.became_file_at is null
           order by s.opened_at, s.id limit 20) w);
end $$;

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

create function public.agent_report_relab_tick(p_signup uuid, p_choice int) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; hops int; a text; pid uuid; made boolean; isfile boolean;
  onlead boolean; note text; linked boolean := false;
  pre text := 'Relab, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_choice is null or p_choice < -1 or p_choice > 4 then raise exception 'Choose one of the homes, or None of these'; end if;
  for i in 1 .. 8 loop
    begin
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
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id and l.id is not null
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and exists (select 1 from public.crm_contact_methods m where m.contact_id = k.id and m.kind = 'email' and m.value_norm = s.email) then
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id;
  end if;
  update public.report_signups set relab_pick = p_choice, relab_ticked_at = now() where id = s.id returning * into s;
  onlead := c.id is not null and l.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  if a is not null and s.address = '' and l.id is not null then
    if l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      note := pre || 'you ticked ' || a || ' as their home. It was not linked to them, because ' || case
        when not onlead then case when c.id is null then 'their record was joined or removed' else 'they are no longer one of the people on this lead' end
        when l.status <> 'open' then 'this lead is closed'
        when l.connected_at is not null then 'you have connected with them, so the lead is yours to shape'
        else 'this lead already has a place' end || '.';
    else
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

create function public.agent_report_follow() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'lead_id', s.lead_id, 'first_name', s.first_name, 'lives', public.report_lives_in(s),
      'looked_at', to_jsonb(s.suburbs_viewed), 'open_count', s.open_count) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id is not null);
end $$;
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

create function public.report_trail_next() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads; st int := nullif(split_part(new.source, ':', 2), '')::int; nx int; s public.report_signups; cid uuid; pid uuid;
begin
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

create function public.report_trail_stop() returns trigger language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  select * into l from public.leads where id = new.id;
  if l.id is null or (l.status = 'open' and l.became_file_at is null and l.connected_at is null) then return null; end if;
  for i in 1 .. 8 loop
    begin
      update public.crm_tasks set done_at = now() where id in (select t.id from public.crm_tasks t
        where t.lead_id = l.id and t.done_at is null and t.source like 'report\_trail:%' for no key update nowait);
      return null;
    exception when lock_not_available then
      if i = 8 then return null; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  return null;
end $$;
create constraint trigger report_trail_stop after update of status, connected_at, became_file_at on public.leads deferrable initially deferred for each row
  when ((old.status = 'open' and new.status <> 'open') or (old.connected_at is null and new.connected_at is not null)
     or (old.became_file_at is null and new.became_file_at is not null)) execute function public.report_trail_stop();

create function public.report_trail_tidy() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.leads l where l.id = new.lead_id and (l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null)) then
    update public.crm_tasks set done_at = now() where id = new.id and done_at is null;
  end if;
  return null;
end $$;
create constraint trigger report_trail_tidy after update on public.crm_tasks deferrable initially deferred for each row
  when (new.done_at is null and new.source like 'report\_trail:%') execute function public.report_trail_tidy();

insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id)
select left('Call ' || s.first_name, 200), now() + interval '1 day', l.contact_id, l.property_id, 'report_trail:1', l.id
  from public.leads l
  cross join lateral (select x.first_name from public.report_signups x where x.lead_id = l.id order by x.opened_at nulls last, x.created_at, x.id limit 1) s
 where l.status = 'open' and l.became_file_at is null and l.connected_at is null and coalesce(l.came_from, '') like 'Dunedin sales report%'
   and not exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%'));

create or replace function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at)
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s)) order by s.created_at), '[]'::jsonb)
    from public.report_signups s where s.lead_id = p_lead);
end $$;

revoke all on function public.report_addr_suburb(text), public.report_addr_key(text), public.report_lives_in(public.report_signups), public.report_trail_start(),
  public.report_trail_next(), public.report_trail_stop(), public.report_trail_tidy() from public, anon, authenticated;
revoke all on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() from public, anon;
grant execute on function public.agent_report_waiting(), public.agent_report_relab_waiting(), public.agent_report_relab_fill(uuid, jsonb),
  public.agent_report_relab_tick(uuid, int), public.agent_report_follow(), public.agent_report_moves() to authenticated;

  -- ── applying 069 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.leads q;
  out := out || case when v_x = leads_before then 'no lead changed; ' else 'A LEAD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_tasks q where coalesce(q.source, '') not like 'report\_trail:%';
  out := out || case when v_x = tasks_before then 'no other step made or changed; ' else 'A STEP CHANGED; ' end;
  out := out || 'the sign-ups already opened (' || start_n || ' leads here) each get the first step once, "Call <first name>" due in a day, and nothing else: ' || (
    (select count(*) from public.crm_tasks where source like 'report\_trail:%') = start_n
    and (select coalesce(string_agg(lead_id::text, ',' order by lead_id), '') from public.crm_tasks where source like 'report\_trail:%') = start_leads
    and not exists (select 1 from public.crm_tasks t join public.leads l on l.id = t.lead_id where t.source like 'report\_trail:%' and (t.source <> 'report_trail:1' or t.done_at is not null
      or t.due_at <> now() + interval '1 day' or t.contact_id is distinct from l.contact_id or t.property_id is distinct from l.property_id
      or t.title <> left('Call ' || (select x.first_name from public.report_signups x where x.lead_id = l.id order by x.opened_at nulls last, x.created_at, x.id limit 1), 200)))) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_property_links q;
  out := out || case when v_x = links_before then 'no owner link changed; ' else 'AN OWNER LINK CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - array['relab_state', 'relab_finds', 'relab_looked_at', 'relab_pick', 'relab_ticked_at'])::text, '|' order by q.id), '')) into v_x from public.report_signups q;
  out := out || case when v_x = signups_before then 'no sign-up changed' else 'A SIGN-UP CHANGED' end
    || ', and each is waiting for Relab (opened) or off: ' || (not exists (select 1 from public.report_signups where relab_state is not null or relab_finds <> '[]'::jsonb or relab_pick is not null)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_report_signups' and p.proname not in ('report_addr_suburb', 'report_addr_key', 'report_lives_in', 'report_trail_start', 'report_trail_next', 'report_trail_stop', 'report_trail_tidy',
       'agent_report_waiting', 'agent_report_relab_waiting', 'agent_report_relab_fill', 'agent_report_relab_tick', 'agent_report_follow', 'agent_report_moves');
  out := out || case when v_x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger
   where not tgisinternal and tgname not in ('report_trail_start', 'report_trail_next', 'report_trail_stop', 'report_trail_tidy');
  out := out || case when v_x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q;
  out := out || case when v_x = pol_before then 'no policy changed; ' else 'A POLICY CHANGED; ' end;
  out := out || 'Row Level Security still on the sign-ups: ' || (select relrowsecurity from pg_class where oid = 'public.report_signups'::regclass) || '; ';
  out := out || 'the agent functions: signed in yes, anon no; helpers and triggers nobody: ' || (
    has_function_privilege('authenticated', 'public.agent_report_waiting()', 'execute') and not has_function_privilege('anon', 'public.agent_report_waiting()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_waiting()', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_waiting()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_fill(uuid, jsonb)', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_fill(uuid, jsonb)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_tick(uuid, int)', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_tick(uuid, int)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_follow()', 'execute') and not has_function_privilege('anon', 'public.agent_report_follow()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_moves()', 'execute') and not has_function_privilege('anon', 'public.agent_report_moves()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_signups(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_lives_in(public.report_signups)', 'execute') and not has_function_privilege('anon', 'public.report_lives_in(public.report_signups)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_addr_suburb(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_next()', 'execute')
    and not has_function_privilege('anon', 'public.report_trail_start()', 'execute') and not has_function_privilege('anon', 'public.report_trail_stop()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_addr_key(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_tidy()', 'execute')) || '; ';
  out := out || 'the stop and the tidy wait for the end of the transaction: ' || ((select count(*) from pg_trigger where tgname in ('report_trail_stop', 'report_trail_tidy', 'report_trail_next')
    and tgdeferrable and tginitdeferred) = 3) || '; ';
  out := out || 'the door unchanged (no report_public_ function changed, as checked above); ';
  out := out || 'the suburb of a typed address: ' || (public.report_addr_suburb('12 Rbsample Street, St Rbclair') = 'Saint Rbclair' and public.report_addr_suburb('12 Rbsample Street') = ''
    and public.report_addr_suburb('Flat 2, 12 Rbsample Street, Rbvale, Dunedin 9012') = 'Rbvale') || '; ';
  -- (second review) the city, region, country and postcode are never the suburb; with no comma, the end of the address against the
  -- Sales library's suburbs (invented ones here, undone with the rest)
  insert into public.market_sales (suburb, sold_on, price, source, address) values ('Rbmosgiel', '2000-01-01', 1, 'other', '1 Rbtest Sale Lane'),
    ('South Rbmosgiel', '2000-01-01', 1, 'other', '2 Rbtest Sale Lane'), ('St Rbkilda', '2000-01-01', 1, 'other', '3 Rbtest Sale Lane');
  out := out || 'never the city, region, country or postcode: ' || (public.report_addr_suburb('12 Rbsample Street, Rbmosgiel, Dunedin') = 'Rbmosgiel'
    and public.report_addr_suburb('12 Rbsample Street, Rbwaverley, Dunedin, New Zealand') = 'Rbwaverley' and public.report_addr_suburb('12 Rbsample St, Rbmosgiel 9024') = 'Rbmosgiel'
    and public.report_addr_suburb('12 Rbsample Street, Dunedin City, Otago, NZ') = '' and public.report_addr_suburb('12 Rbsample Street, Dunedin') = '') || '; ';
  out := out || 'no comma: the end of the address against the Sales library''s suburbs, longest first, in the report''s spelling: ' || (
    public.report_addr_suburb('12 rbsample street rbmosgiel') = 'Rbmosgiel' and public.report_addr_suburb('12 rbsample street south rbmosgiel') = 'South Rbmosgiel'
    and public.report_addr_suburb('12 rbsample street st rbkilda dunedin 9012') = 'Saint Rbkilda' and public.report_addr_suburb('12 rbsample street saint rbkilda') = 'Saint Rbkilda'
    and public.report_addr_suburb('12 rbsample street rbnowhere') = '') || '; ';
  out := out || 'one home however it is written: ' || (public.report_addr_key('12 Rbsample Street, Rbmosgiel') = public.report_addr_key('12 Rbsample St, Rbmosgiel')
    and public.report_addr_key('Flat 2, 12 Rbsample Road, Rbmosgiel, Dunedin 9024') = public.report_addr_key('2/12 rbsample rd rbmosgiel')
    and public.report_addr_key('4 Rbsample Ave, St Rbkilda') = public.report_addr_key('4 RBSAMPLE AVENUE, Saint Rbkilda, New Zealand')
    and public.report_addr_key('12 Rbsample Street, Rbmosgiel') <> public.report_addr_key('12 Rbsample Road, Rbmosgiel')
    and public.report_addr_key('12 Rbsample Street, Rbmosgiel') <> public.report_addr_key('14 Rbsample Street, Rbmosgiel')) || E';\n';

  -- ── 1. Waiting to open ──
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Follow', 'email', 'rb-follow@example.com', 'mobile', '029 9999 9801', 'stamp', good, 'via', 'print', 'tag', 'rb-flyer'), 'rb-fu-net-a');
  tka := j->>'token'; sa := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Typed', 'email', 'rb-typed@example.com', 'mobile', '029 9999 9802', 'stamp', good), 'rb-fu-net-b');
  tkb := j->>'token'; sb := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Nobody', 'email', 'rb-nobody@example.com', 'mobile', '029 9999 9803', 'stamp', good), 'rb-fu-net-c');
  tkc := j->>'token'; sc := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Known', 'email', 'rb-known@example.com', 'mobile', '029 9999 9804', 'stamp', good), 'rb-fu-net-d');
  tkd := j->>'token'; sd := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Pending', 'email', 'rb-pending@example.com', 'mobile', '029 9999 9805', 'stamp', good), 'rb-fu-net-e');
  tke := j->>'token'; se := (j->>'id')::uuid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_waiting();
  out := out || 'waiting to open: the five, name as typed, when, where they came in, when it goes, and no email or mobile: ' || (
    (select count(*) from jsonb_array_elements(j) e where e->>'last_name' in ('Follow', 'Typed', 'Nobody', 'Known', 'Pending')) = 5
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text and e->>'via' = 'print' and e->>'tag' = 'rb-flyer' and e ? 'created_at' and e ? 'goes_at')
    and not exists (select 1 from jsonb_array_elements(j) e where e ? 'email' or e ? 'mobile')) || '; ';
  out := out || 'nothing made from them: ' || (not exists (select 1 from public.report_signups where id in (sa, sb, sc, sd, se) and (lead_id is not null or contact_id is not null))) || '; ';
  perform set_config('request.jwt.claims', '', true);
  -- opened: the person and the lead (068), and the trail's first step
  perform public.report_public_report(tka, 'rb-fu-net-a'); perform public.report_public_report(tkb, 'rb-fu-net-b');
  perform public.report_public_report(tkc, 'rb-fu-net-c'); perform public.report_public_report(tkd, 'rb-fu-net-d');
  select lead_id into la from public.report_signups where id = sa; select lead_id into lb from public.report_signups where id = sb;
  select lead_id into lc from public.report_signups where id = sc; select lead_id into ld from public.report_signups where id = sd;
  perform public.report_public_photos(tka, 'rb-fu-net-a', '{}', 'saint-rbclair'); perform public.report_public_photos(tka, 'rb-fu-net-a', '{}', 'rbhill');
  perform public.report_public_photos(tkc, 'rb-fu-net-c', '{}', 'saint-rbclair');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_waiting();
  out := out || 'opened ones leave Waiting to open, the unopened one stays: ' || (not exists (select 1 from jsonb_array_elements(j) e where e->>'id' in (sa::text, sb::text, sc::text, sd::text))
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'the trail starts at the first open: "Call Rbtest" due in a day, the lead''s one open step: ' || (v_t.title = 'Call Rbtest' and v_t.source = 'report_trail:1'
    and v_t.due_at between now() + interval '23 hours' and now() + interval '25 hours' and v_t.contact_id = (select contact_id from public.leads where id = la)
    and (select count(*) from public.crm_tasks where lead_id = la) = 1) || '; ';
  out := out || 'every new sales report lead gets one: ' || ((select count(*) from public.crm_tasks where lead_id in (la, lb, lc, ld) and done_at is null and source = 'report_trail:1') = 4) || '; ';
  out := out || 'an unopened sign-up makes no lead and no step: ' || ((select lead_id is null from public.report_signups where id = se)
    and not exists (select 1 from public.leads l where l.created_at = now() and coalesce(l.came_from, '') like 'Dunedin sales report%' and l.id not in (la, lb, lc, ld))) || E';\n';

  -- ── 2. Relab, once per person ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_relab_waiting();
  out := out || 'waiting for Relab: the four opened, with the suburbs they looked at, never the unopened one: ' || (
    (select count(*) from jsonb_array_elements(j) e where e->>'id' in (sa::text, sb::text, sc::text, sd::text)) = 4 and not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text and e->>'first_name' = 'Rbtest' and e->>'last_name' = 'Follow' and e->'looked_at' = '["saint-rbclair", "rbhill"]'::jsonb)) || '; ';
  ok := true;
  begin perform public.agent_report_relab_fill(sa, (select jsonb_agg(jsonb_build_object('address', g || ' Rbsample Street', 'suburb', 'Rbvale')) from generate_series(1, 6) g)); ok := false; exception when others then ok := ok and sqlerrm like 'At most 5 homes%'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "owner": "Someone"}]'); ok := false; exception when others then ok := ok and sqlerrm = 'Each home is {address, suburb, since}'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "since": 1066}]'); ok := false; exception when others then ok := ok and sqlerrm = 'The year owned since can''t be read'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "<b>12</b> Rbsample Street"}]'); ok := false; exception when others then ok := ok and sqlerrm like 'A home''s address can''t be read%'; end;
  begin perform public.agent_report_relab_fill(sa, '{"none": true}'); ok := false; exception when others then ok := ok and sqlerrm like 'The finds must be a list%'; end;
  begin perform public.agent_report_relab_fill(se, '[]'); ok := false; exception when others then ok := ok and sqlerrm like 'That sign-up hasn''t been opened%'; end;
  out := out || 'fill refuses more than 5, other fields (an owner''s name), a bad year, markup, a non-list, an unopened sign-up: ' || (ok and (select relab_state is null from public.report_signups where id = sa)) || '; ';
  j := public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "suburb": "St Rbclair", "since": 2016}, {"address": "4 Rbexample Road", "suburb": "Rbdale", "since": null}]');
  j2 := public.agent_report_relab_fill(sa, '[]');
  select * into v_r from public.report_signups where id = sa;
  out := out || 'filled once: 2 homes kept, suburb in the report''s spelling, and a second fill changes nothing: ' || (j->>'state' = 'found' and (j->>'n')::int = 2 and j2->>'already' = 'true'
    and v_r.relab_state = 'found' and jsonb_array_length(v_r.relab_finds) = 2 and v_r.relab_finds->0->>'suburb' = 'Saint Rbclair' and (v_r.relab_finds->0->>'since')::int = 2016
    and v_r.relab_looked_at is not null and v_r.relab_pick is null) || '; ';
  j := public.agent_report_relab_waiting();
  out := out || 'and it leaves the waiting list: ' || (not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text)) || '; ';
  out := out || 'Lives in waits for Tim''s tick: ' || ((select public.report_lives_in(s)->>'source' from public.report_signups s where id = sa) = 'tick') || '; ';
  -- Tim's tick: a new place, the sign-up's own person its owner, the lead a seller lead there (068's path)
  ok := true;
  begin perform public.agent_report_relab_tick(sa, 2); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t one of Relab''s finds for them'; end;
  begin perform public.agent_report_relab_tick(sa, 7); ok := false; exception when others then ok := ok and sqlerrm = 'Choose one of the homes, or None of these'; end;
  begin perform public.agent_report_relab_tick(se, 0); ok := false; exception when others then ok := ok and sqlerrm = 'Relab hasn''t been looked at for them yet'; end;
  j := public.agent_report_relab_tick(sa, 0);
  select * into v_r from public.leads where id = la; v_pid := v_r.property_id;
  out := out || 'a tick past the finds, out of range or before Relab refused: ' || ok || '; ';
  out := out || 'ticked: the lead is a seller lead at a new profile-only place, its place words filled: ' || (j->>'ok' = 'true' and j->>'linked' = 'true' and v_r.kind = 'seller'
    and (select profile_only from public.properties where id = v_pid) and v_r.place = '12 Rbsample Street, Saint Rbclair') || '; ';
  out := out || 'the sign-up''s person its owner (owner link source lead, the lead''s link, their part, the open step''s place): ' || (
    exists (select 1 from public.crm_property_links x join public.report_signups s on s.contact_id = x.contact_id where s.id = sa and x.property_id = v_pid and x.role = 'owner' and x.is_current and x.source = 'lead')
    and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = la and x.property_id = v_pid and x.role = 'owner')
    and exists (select 1 from public.lead_people x where x.lead_id = la and x.part = 'owner')
    and (select property_id from public.crm_tasks where lead_id = la and done_at is null) = v_pid) || '; ';
  out := out || 'Lives in Saint Rbclair, from Relab: ' || (j->'lives'->>'source' = 'relab' and j->'lives'->>'suburb' = 'Saint Rbclair') || '; ';
  out := out || 'a line in the lead''s notes for Tim: ' || ((select notes from public.leads where id = la) like '%you ticked 12 Rbsample Street, Saint Rbclair as their home, so they are its owner on this lead.%') || '; ';
  j := public.agent_report_relab_tick(sa, 0);
  ok := false; begin perform public.agent_report_relab_tick(sa, -1); exception when others then ok := sqlerrm = 'You have already ticked for them'; end;
  out := out || 'the same tick again is harmless; another refused: ' || (j->>'again' = 'true' and ok and (select count(*) from public.properties where id = v_pid) = 1) || '; ';
  -- typed address wins
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tkb, 'rb-fu-net-b', '{"address": "7 Rbsample Road, Rbhill"}');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_report_relab_fill(sb, '[{"address": "9 Rbother Road", "suburb": "Rbdale", "since": 2001}]');
  select property_id into v_pid from public.leads where id = lb;
  j := public.agent_report_relab_tick(sb, 0);
  out := out || 'with an address they typed, a ticked home is not linked: Lives in is theirs, with Relab''s home as the note: ' || (j->>'linked' = 'false' and j->'lives'->>'source' = 'typed'
    and j->'lives'->>'suburb' = 'Rbhill' and j->'lives'->>'other' = '9 Rbother Road, Rbdale' and (select property_id from public.leads where id = lb) = v_pid
    and not exists (select 1 from public.crm_property_links x join public.properties p on p.id = x.property_id where p.address ilike '9 Rbother Road%')) || '; ';
  -- (second review) the same home written two ways is no "different home"
  out := out || 'the typed address and Relab''s, the same home written two ways: no note: ' || ((select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street, Rbmosgiel', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null
    and (select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street, Rbmosgiel, Dunedin 9024', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null
    and (select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null) || '; ';
  -- none found
  j := public.agent_report_relab_fill(sc, '[]');
  out := out || 'none found: Not an owner on Relab: ' || (j->>'state' = 'none' and (select public.report_lives_in(s)->>'source' from public.report_signups s where id = sc) = 'none') || '; ';
  ok := false; begin perform public.agent_report_relab_tick(sc, 0); exception when others then ok := sqlerrm = 'That home isn''t one of Relab''s finds for them'; end;
  out := out || 'and nothing to tick but None of these: ' || (ok and public.agent_report_relab_tick(sc, -1)->'lives'->>'source' = 'none') || '; ';
  -- a home already on Tim's records is never joined (068's rule)
  perform set_config('request.jwt.claims', '', true);
  select x.property_id into v_pid from public.lead_property_for('3 Rbknown Lane, Rbvale') x;
  insert into public.leads (kind, place, property_id, came_from, created_by) values ('seller', '3 Rbknown Lane, Rbvale', v_pid, 'rb-fu other', 'rb-fu');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_report_relab_fill(sd, '[{"address": "3 Rbknown Lane", "suburb": "Rbvale"}]');
  j := public.agent_report_relab_tick(sd, 0);
  select * into v_r from public.leads where id = ld;
  out := out || 'a home already on your leads: not joined, nobody its owner, a line for Tim: ' || (j->>'linked' = 'false' and v_r.kind = 'buyer' and v_r.property_id is null
    and not exists (select 1 from public.crm_property_links where property_id = v_pid) and v_r.notes like '%already on your leads, so this lead was not joined to it.%'
    and j->'lives'->>'source' = 'relab') || '; ';
  perform set_config('request.jwt.claims', '', true);
  ok := false; begin perform public.agent_report_relab_tick(sa, 0); exception when others then ok := sqlerrm = 'Agent only'; end;
  v_n := 0;
  begin perform public.agent_report_relab_fill(sb, '[]'); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_relab_waiting(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_waiting(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_follow(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_moves(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  out := out || 'not signed in as Tim: every one refused: ' || (ok and v_n = 5) || E';\n';

  -- ── 3 and 4. Lives in, looking at; where people look from ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_follow();
  out := out || 'the Leads cards: Lives in and looking at, per lead: ' || (
    exists (select 1 from jsonb_array_elements(j) e where e->>'lead_id' = la::text and e->'lives'->>'suburb' = 'Saint Rbclair' and e->'looked_at' = '["saint-rbclair", "rbhill"]'::jsonb)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'lead_id' = lc::text and e->'lives'->>'source' = 'none')
    and not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)) || '; ';
  j := public.agent_report_moves();
  out := out || 'where people look from: Saint Rbclair to saint-rbclair and to rbhill, Unknown to saint-rbclair, with who: ' || (
    exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Saint Rbclair' and e->>'to' = 'saint-rbclair' and (e->>'n')::int = 1 and e->'who'->0->>'lead_id' = la::text)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Saint Rbclair' and e->>'to' = 'rbhill')
    and exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Unknown' and e->>'to' = 'saint-rbclair' and e->'who'->0->>'lead_id' = lc::text)) || '; ';
  j := public.agent_report_signups(la);
  out := out || 'agent_report_signups also gives the finds, the tick and Lives in: ' || (j->0->>'relab_state' = 'found' and (j->0->>'relab_pick')::int = 0
    and jsonb_array_length(j->0->'relab_finds') = 2 and j->0->'lives'->>'source' = 'relab' and j->0 ?& array['via', 'consent_words', 'suburbs_viewed', 'call_asked_at']) || E';\n';

  -- ── 5. the trail ──
  -- "Ask Tim to call me" (068) finds the trail's open step and brings it forward: still one open step
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tkc, 'rb-fu-net-c', '{"call": true}');
  out := out || '"Ask Tim to call me" brings the trail''s step forward, no second step: ' || ((select count(*) from public.crm_tasks where lead_id = lc and done_at is null) = 1
    and (select title = 'Call Rbtest' and due_at <= now() from public.crm_tasks where lead_id = lc and done_at is null) and j->'person'->>'step' = 'true') || '; ';
  -- ticked done: a week after the sign-up, then a month, then nothing
  perform set_config('request.jwt.claims', agent, true);
  -- the call was made late (the sign-up was 6 days ago): the week check is never due sooner than 3 days after the tick
  update public.report_signups set created_at = created_at - interval '6 days' where id = sa;
  perform public.agent_lead_step(la, '{"done": true}');
  out := out || 'nothing more until Tim''s tap ends: ' || (not exists (select 1 from public.crm_tasks where lead_id = la and done_at is null)) || '; ';
  set constraints all immediate; set constraints all deferred;
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'ticked done late: "Week check: call Rbtest", 3 days after the tick, not the day after: ' || (v_t.title = 'Week check: call Rbtest' and v_t.source = 'report_trail:7'
    and v_t.due_at = now() + interval '3 days' and v_t.due_at > (select created_at + interval '7 days' from public.report_signups where id = sa) and v_t.property_id = (select property_id from public.leads where id = la)) || '; ';
  -- moved with the existing step editing: stays the trail's
  perform public.agent_lead_step(la, jsonb_build_object('title', 'Week check: call Rbtest', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 2, 'YYYY-MM-DD')));
  out := out || 'moved with the step editing, still the trail''s: ' || ((select source = 'report_trail:7' and due_at > now() + interval '1 day' from public.crm_tasks where lead_id = la and done_at is null)) || '; ';
  perform public.agent_lead_step(la, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'then "Month check", 30 days after: ' || (v_t.title = 'Month check: call Rbtest' and v_t.source = 'report_trail:30'
    and v_t.due_at = (select created_at + interval '30 days' from public.report_signups where id = sa)) || '; ';
  perform public.agent_lead_step(la, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'then the trail ends: ' || (not exists (select 1 from public.crm_tasks where lead_id = la and done_at is null) and (select count(*) from public.crm_tasks where lead_id = la) = 3) || '; ';
  -- Tim's own step in the same tap wins
  perform public.agent_lead_step(lb, jsonb_build_object('done', true, 'title', 'Rbtest own step', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 3, 'YYYY-MM-DD')));
  set constraints all immediate; set constraints all deferred;
  out := out || 'ticked with his own new step in the same tap: his step, no trail step beside it: ' || ((select count(*) from public.crm_tasks where lead_id = lb and done_at is null) = 1
    and (select title from public.crm_tasks where lead_id = lb and done_at is null) = 'Rbtest own step') || '; ';
  perform public.agent_lead_step(lb, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'and ticking his own step never restarts the trail: ' || (not exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null)) || '; ';
  -- I've connected: the trail stops
  perform public.agent_lead_connect(lc); set constraints all immediate; set constraints all deferred;
  out := out || '"I''ve connected": the open trail step is closed and nothing follows: ' || (not exists (select 1 from public.crm_tasks where lead_id = lc and done_at is null)) || '; ';
  -- closed: the trail stops
  perform public.agent_lead_close(ld, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  out := out || 'closed: the open trail step is closed and nothing follows: ' || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  perform public.agent_lead_reopen(ld); set constraints all immediate; set constraints all deferred;
  out := out || 'reopened: the trail does not start again: ' || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  -- (second review) a trail step still open on a closed lead (as when the stop found it held by a "Same person" join): the transaction
  -- that changes it closes it when it ends
  perform public.agent_lead_close(ld, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call Rbtest', now(), (select contact_id from public.leads where id = ld), null, 'report_trail:1', ld);
  update public.crm_tasks set contact_id = contact_id where lead_id = ld and done_at is null;
  out := out || 'a trail step left open on a closed lead: open until the change ends, then closed: ' || (exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '/';
  set constraints all immediate; set constraints all deferred;
  out := out || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  perform public.agent_lead_reopen(ld); set constraints all immediate; set constraints all deferred;
  -- (second review) closed and reopened in the same transaction: the step stays (the stop reads the lead when the transaction ends)
  perform public.agent_lead_step(lb, jsonb_build_object('title', 'Rbtest keep step', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 3, 'YYYY-MM-DD')));
  update public.crm_tasks set source = 'report_trail:30' where lead_id = lb and done_at is null;
  perform public.agent_lead_close(lb, 'not_selling', ''); perform public.agent_lead_reopen(lb); set constraints all immediate; set constraints all deferred;
  out := out || 'closed and reopened before the tap ends: the trail step stays: ' || (exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null and title = 'Rbtest keep step')) || '; ';
  update public.crm_tasks set done_at = now() where lead_id = lb and done_at is null; set constraints all immediate; set constraints all deferred;
  perform set_config('request.jwt.claims', '', true);
  -- a second sign-up of the same person on their open sales report lead never restarts it (the lead is reused, it already had a trail)
  update public.report_signups set lead_id = null where id = sb;
  update public.report_signups set lead_id = lb where id = sb;
  out := out || 'a lead that had a trail never starts it again: ' || (not exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null)) || '; ';
  out := out || 'nothing sent to LockedOn: ' || (not exists (select 1 from public.leads where id in (la, lb, lc, ld) and lockedon_added_at is not null)) || '; ';
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
