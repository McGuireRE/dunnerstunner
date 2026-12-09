-- Cornerstone hub: the music site grows into a whole-church app. Same Supabase project (cornerstone-music).
-- Migrations 001 and 002 are in ../../music/migrations. Everything here is additive: no table or column is dropped.
-- No personal data lives in this file: people, vetting dates and SOP text are loaded straight into the database.

-- ---------- groups (ministries) and their duties ----------
create table public.groups(
  id text primary key check (id ~ '^[a-z0-9_]{2,40}$'),
  name text not null check (length(trim(name)) > 0),
  blurb text,
  sort int not null default 100,
  on_sunday boolean not null default false,   -- its duties are rostered on Sunday services
  active boolean not null default true,
  created_at timestamptz not null default now());
insert into public.groups(id, name, sort, on_sunday, blurb) values
  ('service', 'Sunday service', 10, true, 'Speaker and service lead'),
  ('music', 'Music', 20, true, 'Singers and musicians'),
  ('tech', 'Sound and slides', 30, true, null),
  ('hospitality', 'Communion and morning tea', 40, true, null),
  ('kids', 'Children''s ministry', 50, true, 'Creche and kids'' programme. Current police vetting is needed.'),
  ('carpark', 'Car park', 60, true, null),
  ('building', 'Building care', 70, false, 'Cleaning at Filleul Street and Wray Street Hall'),
  ('foodshare', 'Foodshare', 80, false, 'Food parcels with KiwiHarvest'),
  ('finance', 'Finance and admin', 90, false, null);

alter table public.roles
  add column active boolean not null default true,
  add column needs_vetting boolean not null default false,
  add constraint roles_grp_fkey foreign key (grp) references public.groups(id);
insert into public.roles(id, label, sort, grp, needs_vetting) values
  ('communion', 'Communion setup', 20, 'hospitality', false),
  ('morning_tea', 'Morning tea', 21, 'hospitality', false),
  ('creche', 'Creche', 30, 'kids', true),
  ('kids_lead', 'Kids'' programme leader', 31, 'kids', true),
  ('kids_help', 'Kids'' helper', 32, 'kids', true),
  ('carpark', 'Car park', 40, 'carpark', false),
  ('clean_filleul', 'Filleul Street clean', 50, 'building', false),
  ('clean_wray', 'Wray Street Hall clean', 51, 'building', false),
  ('food_pickup', 'Food pickup', 60, 'foodshare', false),
  ('food_pack', 'Parcel packing', 61, 'foodshare', false);

create table public.group_leaders(
  group_id text not null references public.groups(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  primary key (group_id, person_id));
create index on public.group_leaders(person_id);

-- Church-wide jobs that are not a roster duty.
create table public.offices(
  person_id uuid not null references public.people(id) on delete cascade,
  office text not null check (office in ('treasurer', 'vetting_agent', 'sop_editor', 'hall_bookings')),
  primary key (person_id, office));

create table public.locations(
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  address text, notes text,
  active boolean not null default true,
  created_at timestamptz not null default now());
insert into public.locations(name, address) values
  ('Filleul Street building', '26 Filleul Street'), ('Wray Street Hall', null), ('Car park', null);

-- A dated event can now belong to one group (a cleaning week, a Foodshare day) as well as being a Sunday or special service.
alter table public.services
  add column group_id text references public.groups(id),
  add column location_id uuid references public.locations(id),
  add column start_time time, add column end_time time;
-- A dated event with a group_id belongs to that group (kind 'special'); the kind check is unchanged.
-- (An index on services(date) went in first, as its own migration: hub_services_date_index.)

-- ---------- SOPs (how-to guides) ----------
create table public.sops(
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) > 0),
  body text not null default '',
  group_id text references public.groups(id),
  audience text not null default 'all' check (audience in ('all', 'group', 'admins')),
  author text,
  active boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.people(id),
  created_at timestamptz not null default now());
create table public.sop_roles(
  sop_id uuid not null references public.sops(id) on delete cascade,
  role_id text not null references public.roles(id) on delete cascade,
  primary key (sop_id, role_id));
create table public.sop_files(
  id uuid primary key default gen_random_uuid(),
  sop_id uuid not null references public.sops(id) on delete cascade,
  path text not null unique, name text not null,
  created_at timestamptz not null default now());

-- ---------- police vetting ----------
-- A row can sit unlinked (name only) until someone who may see vetting links it to a person.
create table public.vetting(
  id uuid primary key default gen_random_uuid(),
  person_id uuid references public.people(id) on delete set null,
  name text not null check (length(trim(name)) > 0),
  processed_on date, note text,
  updated_at timestamptz not null default now());
create index on public.vetting(person_id);

-- ---------- supplies, receipts, hall bookings ----------
create table public.supplies(
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  group_id text references public.groups(id),
  location_id uuid references public.locations(id),
  buy_from text, keep text, note text,
  low boolean not null default false, low_at timestamptz, low_by uuid references public.people(id),
  active boolean not null default true, sort int not null default 100,
  created_at timestamptz not null default now());
create table public.receipts(
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.people(id),
  amount numeric(10,2) not null check (amount > 0),
  what text not null check (length(trim(what)) > 0),
  purchased_on date not null,
  group_id text references public.groups(id),
  file_path text, file_name text,
  status text not null default 'submitted' check (status in ('submitted', 'queried', 'reimbursed')),
  reply text, paid_at timestamptz, paid_by uuid references public.people(id),
  created_at timestamptz not null default now());
create index on public.receipts(person_id);
create table public.bookings(
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null references public.locations(id),
  date date not null, start_time time, end_time time,
  title text not null check (length(trim(title)) > 0),
  contact text, notes text,
  created_by uuid references public.people(id),
  created_at timestamptz not null default now(),
  check (end_time is null or start_time is null or end_time > start_time));
create index on public.bookings(date);

-- ---------- who may do what ----------
create function public.leads_group(g text) returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (select 1 from public.group_leaders l where l.group_id = g and l.person_id in (select public.me_ids())) $$;
create function public.leads_role(r text) returns boolean language sql stable security definer set search_path = '' as $$
  select public.leads_group((select grp from public.roles where id = r)) $$;
create function public.is_leader() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_admin() or exists (select 1 from public.group_leaders where person_id in (select public.me_ids())) $$;
create function public.has_office(o text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.offices where office = o and person_id in (select public.me_ids())) $$;
create function public.in_group(g text) returns boolean language sql stable security definer set search_path = '' as $$
  select public.leads_group(g) or exists (select 1 from public.person_roles pr join public.roles r on r.id = pr.role_id
    where r.grp = g and pr.person_id in (select public.me_ids())) $$;
create function public.can_edit_sop(g text) returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_admin() or public.has_office('sop_editor') or (g is not null and public.leads_group(g)) $$;
create function public.sees_vetting() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_webmaster() or public.has_office('vetting_agent') $$;
create function public.sees_receipts() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_webmaster() or public.has_office('treasurer') $$;
create function public.runs_bookings() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_admin() or public.has_office('hall_bookings') $$;

-- Vetting lasts three years. Leaders see only current, due or expired; the dates stay with the vetting agent.
create function private.vetting_ok(p uuid, d date) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.vetting v where v.person_id = p and v.processed_on is not null
    and (v.processed_on + interval '3 years')::date >= d) $$;
create function public.vetting_states() returns table(person_id uuid, state text) language sql stable security definer set search_path = '' as $$
  with t as (select (now() at time zone 'Pacific/Auckland')::date as d),
  x as (select v.person_id, max((v.processed_on + interval '3 years')::date) as ex from public.vetting v
        where v.person_id is not null and v.processed_on is not null group by 1)
  select x.person_id, case when x.ex < t.d then 'expired' when x.ex < t.d + 90 then 'due' else 'current' end
  from x, t where public.is_leader() or public.sees_vetting() or x.person_id in (select public.me_ids()) $$;

-- Nobody goes on a duty that needs vetting unless their vetting covers that date. Holds for swaps and admins too.
create function private.guard_slot() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_date date;
begin
  if coalesce((select needs_vetting from public.roles where id = new.role_id), false) then
    select date into v_date from public.services where id = new.service_id;
    if not private.vetting_ok(new.person_id, v_date) then
      raise exception '% needs current police vetting before going on this duty', (select name from public.people where id = new.person_id);
    end if;
  end if;
  return new;
end $$;
create trigger guard_slot before insert or update of person_id, role_id on public.slots for each row execute function private.guard_slot();
-- Only an admin can take the vetting requirement off a duty.
create function private.guard_role() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.needs_vetting and not new.needs_vetting and auth.uid() is not null and not public.is_admin() then
    raise exception 'Only an admin can remove the vetting requirement from a duty';
  end if;
  return new;
end $$;
create trigger guard_role before update on public.roles for each row execute function private.guard_role();
-- Only the webmaster can name the vetting agent.
create function private.guard_office() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(new.office, old.office) = 'vetting_agent' and auth.uid() is not null and not public.is_webmaster() then
    raise exception 'Only the webmaster can change the vetting agent';
  end if;
  return coalesce(new, old);
end $$;
create trigger guard_office before insert or update or delete on public.offices for each row execute function private.guard_office();

alter table public.groups enable row level security;
alter table public.group_leaders enable row level security;
alter table public.offices enable row level security;
alter table public.locations enable row level security;
alter table public.sops enable row level security;
alter table public.sop_roles enable row level security;
alter table public.sop_files enable row level security;
alter table public.vetting enable row level security;
alter table public.supplies enable row level security;
alter table public.receipts enable row level security;
alter table public.bookings enable row level security;

create policy read on public.groups for select to authenticated using (public.is_member());
create policy ins on public.groups for insert to authenticated with check (public.is_admin());
create policy upd on public.groups for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy read on public.group_leaders for select to authenticated using (public.is_member());
create policy ins on public.group_leaders for insert to authenticated with check (public.is_admin());
create policy del on public.group_leaders for delete to authenticated using (public.is_admin());
create policy read on public.offices for select to authenticated using (public.is_member());
create policy ins on public.offices for insert to authenticated with check (public.is_admin());
create policy del on public.offices for delete to authenticated using (public.is_admin());
create policy read on public.locations for select to authenticated using (public.is_member());
create policy ins on public.locations for insert to authenticated with check (public.is_admin());
create policy upd on public.locations for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- Duties: admins everywhere, leaders inside their own group. Removing a duty means switching it off, so history is kept.
create policy ins on public.roles for insert to authenticated with check (public.leads_group(grp));
create policy upd on public.roles for update to authenticated using (public.leads_group(grp)) with check (public.leads_group(grp));

-- (The changes to the existing slots, person_roles, people and services rules are in 004_hub_leader_policies.sql.)

create policy read on public.sops for select to authenticated using (public.is_member()
  and (active or public.can_edit_sop(group_id))
  and (audience = 'all' or public.is_admin() or public.has_office('sop_editor')
       or (audience = 'group' and group_id is not null and public.in_group(group_id))));
create policy ins on public.sops for insert to authenticated with check (public.can_edit_sop(group_id));
create policy upd on public.sops for update to authenticated using (public.can_edit_sop(group_id)) with check (public.can_edit_sop(group_id));
create policy del on public.sops for delete to authenticated using (public.is_admin() or public.has_office('sop_editor'));
create policy read on public.sop_roles for select to authenticated using (public.is_member());
create policy ins on public.sop_roles for insert to authenticated
  with check (exists (select 1 from public.sops s where s.id = sop_id and public.can_edit_sop(s.group_id)));
create policy del on public.sop_roles for delete to authenticated
  using (exists (select 1 from public.sops s where s.id = sop_id and public.can_edit_sop(s.group_id)));
create policy read on public.sop_files for select to authenticated using (exists (select 1 from public.sops s where s.id = sop_id));
create policy ins on public.sop_files for insert to authenticated
  with check (exists (select 1 from public.sops s where s.id = sop_id and public.can_edit_sop(s.group_id)));
create policy del on public.sop_files for delete to authenticated
  using (exists (select 1 from public.sops s where s.id = sop_id and public.can_edit_sop(s.group_id)));

create policy read on public.vetting for select to authenticated using (public.sees_vetting());
create policy ins on public.vetting for insert to authenticated with check (public.sees_vetting());
create policy upd on public.vetting for update to authenticated using (public.sees_vetting()) with check (public.sees_vetting());
create policy del on public.vetting for delete to authenticated using (public.sees_vetting());

create policy read on public.supplies for select to authenticated using (public.is_member());
create policy ins on public.supplies for insert to authenticated with check (public.is_admin() or (group_id is not null and public.leads_group(group_id)));
create policy upd on public.supplies for update to authenticated
  using (public.is_admin() or (group_id is not null and public.leads_group(group_id)))
  with check (public.is_admin() or (group_id is not null and public.leads_group(group_id)));

-- A receipt is seen by the person who lodged it, the treasurer and the webmaster only.
create policy read on public.receipts for select to authenticated using (person_id in (select public.me_ids()) or public.sees_receipts());
create policy ins on public.receipts for insert to authenticated
  with check (person_id in (select public.me_ids()) and status = 'submitted' and paid_at is null and paid_by is null and reply is null);
create policy upd on public.receipts for update to authenticated using (public.sees_receipts()) with check (public.sees_receipts());
create policy del on public.receipts for delete to authenticated
  using ((person_id in (select public.me_ids()) and status <> 'reimbursed') or public.sees_receipts());

create policy read on public.bookings for select to authenticated using (public.is_member());
create policy ins on public.bookings for insert to authenticated with check (public.runs_bookings());
create policy upd on public.bookings for update to authenticated using (public.runs_bookings()) with check (public.runs_bookings());
create policy del on public.bookings for delete to authenticated using (public.runs_bookings());

-- Anyone on the team can say an item is running low, or that it has been restocked.
create function public.flag_supply(p_id uuid, p_low boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'Please sign in first'; end if;
  update public.supplies set low = p_low, low_at = case when p_low then now() end,
    low_by = case when p_low then (select m from public.me_ids() m limit 1) end
    where id = p_id and active;
  if not found then raise exception 'That item is no longer on the list'; end if;
end $$;

-- The treasurer hears about each new receipt (once emails are on).
create function private.receipt_new() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.queue('receipt', (select array_agg(person_id) from public.offices where office = 'treasurer'),
    'Receipt to reimburse: $' || to_char(new.amount, 'FM999990.00'),
    '<p>' || private.esc((select name from public.people where id = new.person_id)) || ' has lodged a receipt for $' || to_char(new.amount, 'FM999990.00')
    || ' (' || private.esc(new.what) || ', bought ' || private.day(new.purchased_on) || ').</p><p><a href="' || private.site() || '">Open the app</a></p>');
  return new;
end $$;
create trigger receipt_new after insert on public.receipts for each row execute function private.receipt_new();

-- Files: one private store for SOP attachments and receipt photos. 10 MB each.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types) values ('hub', 'hub', false, 10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'application/msword', 'text/plain']);
create policy hub_read on storage.objects for select to authenticated
  using (bucket_id = 'hub' and public.is_member() and (name like 'sop/%' or owner_id = auth.uid()::text or public.sees_receipts()));
create policy hub_add on storage.objects for insert to authenticated
  with check (bucket_id = 'hub' and public.is_member()
    and (name like 'receipt/%' or (name like 'sop/%' and (public.is_leader() or public.has_office('sop_editor')))));
create policy hub_del on storage.objects for delete to authenticated
  using (bucket_id = 'hub' and (owner_id = auth.uid()::text or public.is_admin()));

-- Asking for cover on a vetted duty only asks people whose vetting covers the date.
create or replace function public.request_cover(p_slot uuid, p_note text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare s record; v_id uuid; v_who text; v_to uuid[];
begin
  select sl.id, sl.person_id, sl.role_id, sl.service_id, sv.date, r.label, r.needs_vetting into s
    from public.slots sl join public.services sv on sv.id = sl.service_id join public.roles r on r.id = sl.role_id where sl.id = p_slot;
  if not found then raise exception 'That roster spot no longer exists'; end if;
  if s.date < (now() at time zone 'Pacific/Auckland')::date then raise exception 'That date has passed'; end if;
  if not (s.person_id in (select public.me_ids()) or public.leads_role(s.role_id)) then raise exception 'Only the person rostered, their group leader or an admin can ask for cover'; end if;
  if exists (select 1 from public.swaps where slot_id = p_slot and status = 'open') then raise exception 'Cover has already been asked for'; end if;
  insert into public.swaps(slot_id, requested_by, note) values (p_slot, s.person_id, nullif(trim(p_note), '')) returning id into v_id;
  select name into v_who from public.people where id = s.person_id;
  select array_agg(p.id) into v_to from public.people p
    where p.active and p.id <> s.person_id
      and exists (select 1 from public.person_roles pr where pr.person_id = p.id and pr.role_id = s.role_id)
      and not exists (select 1 from public.slots x where x.service_id = s.service_id and x.person_id = p.id)
      and not exists (select 1 from public.away a where a.person_id = p.id and s.date between a.from_date and a.to_date)
      and (not s.needs_vetting or private.vetting_ok(p.id, s.date));
  perform private.queue('cover_ask', v_to, 'Can you cover ' || s.label || ' on ' || private.day(s.date) || '?',
    '<p>' || private.esc(v_who) || ' can''t make ' || private.esc(s.label) || ' on ' || private.day(s.date) || '.</p>'
    || case when nullif(trim(p_note), '') is not null then '<p>"' || private.esc(p_note) || '"</p>' else '' end
    || '<p>If you can step in, open the roster and tap "I''ll cover it". First in gets it.</p><p><a href="' || private.site() || '">Open the roster</a></p>');
  return v_id;
end $$;
create or replace function public.cancel_cover(p_swap uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.swaps w set status = 'cancelled' where w.id = p_swap and w.status = 'open'
    and (w.requested_by in (select public.me_ids()) or public.leads_role((select role_id from public.slots where id = w.slot_id)));
  if not found then raise exception 'That request is no longer open'; end if;
end $$;

-- On the first Monday of each month the vetting agent (or the webmaster, if there is none) gets a list of vetting due or lapsed.
create function private.vetting_digest() returns void language plpgsql security definer set search_path = '' as $$
declare v_day date := (now() at time zone 'Pacific/Auckland')::date; v_ref uuid := md5('vetting ' || to_char(v_day, 'YYYY-MM'))::uuid; v_txt text; v_to uuid[];
begin
  if exists (select 1 from private.marks where kind = 'vetting' and ref = v_ref) then return; end if;
  insert into private.marks values ('vetting', v_ref);
  select string_agg('<li>' || private.esc(x.name) || ': ' || case when x.ex < v_day then 'lapsed' else 'due by ' || private.day(x.ex) end || '</li>', '' order by x.ex) into v_txt
    from (select coalesce(p.name, v.name) as name, max((v.processed_on + interval '3 years')::date) as ex
          from public.vetting v left join public.people p on p.id = v.person_id
          where v.processed_on is not null and coalesce(p.active, true) group by v.person_id, coalesce(p.name, v.name)) x
    where x.ex < v_day + 90;
  if v_txt is null then return; end if;
  select array_agg(person_id) into v_to from public.offices where office = 'vetting_agent';
  if v_to is null then select array_agg(id) into v_to from public.people where active and level = 'webmaster'; end if;
  perform private.queue('vetting', v_to, 'Police vetting due or lapsed',
    '<p>These children''s workers have vetting that has lapsed or is due within three months.</p><ul>' || v_txt || '</ul><p><a href="' || private.site() || '">Open the app</a></p>');
end $$;
select cron.schedule('hub-vetting', '0 * * * *', $$select private.vetting_digest()
  where extract(isodow from now() at time zone 'Pacific/Auckland') = 1 and extract(hour from now() at time zone 'Pacific/Auckland') = 9
    and extract(day from now() at time zone 'Pacific/Auckland') <= 7$$);

-- The addresses the app is served from. The mail function checks sign-in links and browser requests against this list,
-- so moving to a new domain is one new entry here (and site_url, which the reminder emails link to).
insert into private.settings(key, value) values
  ('site_urls', 'https://packages.dunnerstunner.co.nz/music/,https://packages.dunnerstunner.co.nz/cornerstone/')
  on conflict (key) do update set value = excluded.value;
create function public.site_list() returns text[] language sql stable security definer set search_path = '' as $$
  select string_to_array(coalesce((select value from private.settings where key = 'site_urls'), ''), ',') $$;

grant execute on function public.leads_group(text), public.leads_role(text), public.is_leader(), public.has_office(text), public.in_group(text),
  public.can_edit_sop(text), public.sees_vetting(), public.sees_receipts(), public.runs_bookings(), public.vetting_states(),
  public.flag_supply(uuid, boolean), public.request_cover(uuid, text), public.cancel_cover(uuid) to authenticated;
grant execute on function public.site_list() to service_role;
