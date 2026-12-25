-- Rollback test for migration 086 (area reports). Run with onboarding/tests/area-reports-rollback.js, which puts the whole migration inside
-- the block, so one statement applies it, runs the checks and then raises, which undoes it all: no table, column, function or row is kept.
-- Every check that failed is named after FAILED; none is the pass. Written to run as the practice run on LIVE (whoever runs it there once
-- Tim says so, not the builder) as well as on the local stand-in (the chain sales-report-standin.sql describes, up to 079). It reads what is
-- already there only to show nothing stored changes, and writes invented rows of its own (names Rb..., suburbs Rbvale, Rbhill, Rbdale and St
-- or Saint Rbclair, emails at example.com, mobiles 029 9999 99xx). Nothing is emailed: the emails are the edge function's, never called here.
-- It prints the names of checks and counts only: never a name, address, email or figure from a real row.
do $t$
declare j jsonb; j2 jsonb; b jsonb; x text; n int; r uuid; r2 uuid; r3 uuid; rp uuid; c1 uuid; c2 uuid; c3 uuid; l1 uuid; l2 uuid; l3 uuid; p1 uuid; p2 uuid; p3 uuid; v1 uuid; s1 uuid; s2 uuid; s3 uuid; code text; code2 text; sealed text; nt int; c4 uuid; c5 uuid; c6 uuid; c7 uuid; l4 uuid; p4 uuid; p5 uuid; r4 uuid; r5 uuid; r6 uuid; m1 uuid; ops text[]; op text; seen timestamptz; ta timestamptz; tb timestamptz; tt timestamptz; bad text := ''; td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
  fn0 text; trg0 text; pol0 text; gr0 text; leads0 text; sales0 text; sp0 text; t0 timestamptz; fnx text[]; q text; rl text;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  create temp table rb_ck (i serial, what text, ok boolean) on commit drop;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fn0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg0 from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.schemaname, z.tablename, z.policyname)) into pol0 from pg_policies z;
  select md5(string_agg(z.grantee || z.table_schema || z.table_name || z.privilege_type, ',' order by z.grantee, z.table_schema, z.table_name, z.privilege_type)) into gr0 from information_schema.role_table_grants z where z.table_schema in ('public', 'storage');
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into leads0 from public.leads z;
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into sales0 from public.market_sales z;
  select md5(to_jsonb(z)::text) into sp0 from public.site_profile z where z.id;

  alter table public.leads add column prospective_seller_at timestamptz;   -- the first send still standing of its seller area reports (area_report_mark)
alter table public.site_profile add column booking_url text not null default ''
  check (length(booking_url) <= 300 and (booking_url = '' or booking_url ~ '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/[^[:space:]"''<>]*)?$'));

create table public.area_reports (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('seller', 'buyer')),
  contact_id uuid references public.crm_contacts(id) on delete set null,
  lead_id uuid references public.leads(id) on delete set null,
  property_id uuid references public.properties(id) on delete set null,
  started_from text not null check (started_from in ('lead', 'person', 'property')),
  for_name text not null default '' check (length(for_name) <= 120),
  subject jsonb not null default '{}'::jsonb check (jsonb_typeof(subject) = 'object' and length(subject::text) <= 2000),   -- address, bedrooms, floor_m2, land_m2, as used
  typed text[] not null default '{}' check (typed <@ array['bedrooms', 'floor_m2', 'land_m2']),   -- the home's facts Tim typed here, not on its property's profile yet
  gave jsonb not null default '{}'::jsonb check (jsonb_typeof(gave) = 'object'),   -- the facts this report put on that profile, so a figure he puts right here is put right there too
  own_listing boolean,   -- a buyer looking at one of Tim's own listings; null: he hasn't said yet (asked once there is an address)
  suburbs text[] not null default '{}' check (cardinality(suburbs) <= 16),   -- the main one first
  choose_by text not null default 'price' check (choose_by in ('price', 'floor')),
  price_low integer check (price_low between 1 and 999999999),
  price_high integer check (price_high between 1 and 999999999),
  floor_tol integer not null default 20 check (floor_tol in (10, 20, 30, 40)),
  left_out uuid[] not null default '{}' check (cardinality(left_out) <= 500),
  clip_id uuid references public.header_clips(id) on delete set null,
  review_id uuid references public.tim_reviews(id) on delete set null,
  status text not null default 'draft' check (status in ('draft', 'ready', 'sent', 'off')),
  slug text check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(slug) <= 60),
  token_hash text unique check (token_hash ~ '^[0-9a-f]{64}$'),
  sent_at timestamptz,
  sent_how text check (sent_how in ('text', 'email', 'link')),
  sent_touch uuid references public.crm_communications(id) on delete set null,   -- the touch the send wrote, taken off by "Not sent after all"
  sent_prev timestamptz,                                                          -- the person's last contact before it, put back by the same
  changed_at timestamptz not null default clock_timestamp(),                     -- Tim's last change to the choices
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by text not null default '' check (length(created_by) <= 254),
  check (not own_listing or (kind = 'buyer' and choose_by = 'floor' and price_low is null and price_high is null)),
  check (kind = 'buyer' or (choose_by = 'price' and own_listing is false)),
  check ((status = 'draft') = (token_hash is null) and (token_hash is null) = (slug is null)),
  check (status <> 'sent' or sent_at is not null),
  check ((sent_at is null) = (sent_how is null))
);
create index area_reports_contact on public.area_reports (contact_id);
create index area_reports_lead on public.area_reports (lead_id);
create index area_reports_property on public.area_reports (property_id);
create trigger touch_area_reports before update on public.area_reports for each row execute function public.touch_updated();

create table public.area_report_copies (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.area_reports(id),
  version integer not null check (version between 1 and 1000),
  content jsonb not null check (jsonb_typeof(content) = 'object' and length(content::text) <= 2000000),
  media jsonb not null default '{}'::jsonb check (jsonb_typeof(media) = 'object'),
  photos jsonb not null default '{}'::jsonb check (jsonb_typeof(photos) = 'object'),   -- {the row's place in content.rows: [paths]}
  sale_ids uuid[] not null default '{}',
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  made_at timestamptz not null default clock_timestamp(),
  made_by text not null check (length(made_by) <= 254),
  unique (report_id, version)
);
create trigger area_report_copies_fixed before update or delete on public.area_report_copies for each row execute function public.no_change();

create table public.area_report_visits (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.area_reports(id),
  copy_id uuid not null references public.area_report_copies(id),
  at timestamptz not null default now(),
  visit integer not null check (visit >= 1),
  told_at timestamptz,
  tell_error text check (length(tell_error) <= 300),
  unique (report_id, visit)
);

alter table public.area_reports enable row level security;
alter table public.area_report_copies enable row level security;
alter table public.area_report_visits enable row level security;
create policy area_reports_agent_read on public.area_reports for select to authenticated using (public.is_agent());
create policy area_report_copies_agent_read on public.area_report_copies for select to authenticated using (public.is_agent());
create policy area_report_visits_agent_read on public.area_report_visits for select to authenticated using (public.is_agent());
revoke all on public.area_reports, public.area_report_copies, public.area_report_visits from public, anon, authenticated, service_role;
grant select on public.area_reports, public.area_report_copies, public.area_report_visits to authenticated;

create function public.area_report_code(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  select left(regexp_replace(encode(extensions.hmac(p_id::text || ':area-report-link', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '[^A-Za-z0-9]', '', 'g'), 14)
$$;
create function public.area_report_expand(p text[]) returns text[] language plpgsql stable security definer set search_path = public as $$
declare g jsonb := public.report_groups(); out text[] := '{}'; s text; m jsonb; x text;
begin
  foreach s in array coalesce(p, '{}'::text[]) loop
    s := public.report_suburb(left(coalesce(s, ''), 80));
    if s = '' or lower(s) = any (select lower(q) from unnest(out) q) then continue; end if;
    if s !~ '^[[:alpha:]][[:alpha:] ''().-]{0,59}$' then raise exception 'Check the suburb''s name'; end if;
    out := out || s;
    select e->'suburbs' into m from jsonb_array_elements(g) e where exists (select 1 from jsonb_array_elements_text(e->'suburbs') y where lower(y) = lower(s)) limit 1;
    if found then
      for x in select y from jsonb_array_elements_text(m) y loop
        if not lower(x) = any (select lower(q) from unnest(out) q) then out := out || x; end if;
      end loop;
    end if;
  end loop;
  if cardinality(out) > 16 then raise exception 'That is too many suburbs. A report holds up to 16'; end if;
  return out;
end $$;
create function public.area_report_units(p text[]) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare g jsonb := public.report_groups(); out jsonb := '[]'::jsonb; s text; e jsonb; done text[] := '{}'; w text[];
begin
  foreach s in array coalesce(p, '{}'::text[]) loop
    if lower(s) = any (done) then continue; end if;
    e := null;
    select x into e from jsonb_array_elements(g) x where exists (select 1 from jsonb_array_elements_text(x->'suburbs') y where lower(y) = lower(s)) limit 1;
    if e is null then
      out := out || jsonb_build_object('name', s, 'words', s, 'suburbs', jsonb_build_array(s)); done := done || lower(s);
    else
      w := array(select y from jsonb_array_elements_text(e->'suburbs') y order by y);
      out := out || jsonb_build_object('name', e->>'name', 'words', case when cardinality(w) > 1 then array_to_string(w[1:cardinality(w) - 1], ', ') || ' and ' || w[cardinality(w)] else w[1] end, 'suburbs', to_jsonb(w));
      done := done || array(select lower(y) from unnest(w) y);
    end if;
  end loop;
  return out;
end $$;
create function public.area_report_sales(p_suburbs text[] default null) returns table (id uuid, address text, suburb text, sold_on date, price integer, bedrooms integer,
  floor_m2 numeric, land_m2 numeric, days integer, kind text, photos jsonb, earlier boolean)
language plpgsql stable security definer set search_path = public as $$
declare w record; spell jsonb; raws text[]; ids uuid[]; want text[] := array(select lower(x) from unnest(p_suburbs) x);
begin
  select * into w from public.report_window();
  select coalesce(jsonb_object_agg(q.s, public.report_suburb(q.s)), '{}'::jsonb) into spell from (
    select distinct coalesce(m.suburb, '') s from public.market_sales m
    union select distinct coalesce(c.value #>> '{}', '') from public.sale_corrections c where c.field = 'suburb' and c.cleared_at is null) q;
  if p_suburbs is not null then
    raws := array(select k.key from jsonb_each_text(spell) k where lower(k.value) = any (want));
    ids := array(select m.id from public.market_sales m where m.suburb = any (raws)
      union select m.id from public.sale_corrections c join public.market_sales m on (c.sale_id = m.id or (c.sale_id is null and c.prop_key = m.addr_key))
        where c.field = 'suburb' and c.cleared_at is null and coalesce(c.value #>> '{}', '') = any (raws));
  end if;
  return query
    select s.id, public.ap_suburb_name(s.address), spell->>coalesce(s.suburb, ''), s.sold_on, s.price, s.bedrooms, s.floor_m2, s.land_m2, s.days_to_sell,
        case when s.kind = 'home' and s.land_m2 > 5000 then 'acre' else s.kind end,
        (select coalesce(jsonb_agg(e.x->>'path' order by (e.x->>'position')::int nulls last, e.o), '[]'::jsonb) from jsonb_array_elements(coalesce(s.photos, '[]'::jsonb)) with ordinality as e(x, o)
          where coalesce(e.x->>'path', '') ~ '^sales/[A-Za-z0-9/._-]{1,250}$' and e.x->>'path' !~ '\.\.'),
        coalesce(s.photos_earlier, false)
      from public.sales_library_read('prospects', ids) s
     where s.sold_on >= w.from_on and s.sold_on <= w.to_on and s.counts and not s.left_out and s.price > 0 and (p_suburbs is null or s.suburb = any (raws))
     order by s.sold_on desc, s.address collate "C", s.price, s.id;
end $$;
create function public.area_report_facts(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(k.f, public.ql_num(v.value)) filter (where public.ql_num(v.value) > 0), '{}'::jsonb)
    from (values ('pBed', 'bedrooms'), ('pFloor', 'floor_m2'), ('pLand', 'land_m2')) k(key, f)
    join public.property_profile c on c.property_id = p_property and c.key = k.key join public.property_fact_values v on v.id = c.value_id
$$;
create function public.area_report_listings() returns setof public.properties language sql stable security definer set search_path = public as $$
  select * from public.properties p where p.stage in ('signed', 'live', 'under_offer') and not p.profile_only
$$;
create function public.area_report_own(p_property uuid, p_address text) returns boolean language plpgsql stable security definer set search_path = public as $$
declare k text := public.sales_prop_key(p_address);
begin
  return exists (select 1 from public.area_report_listings() p where p.id = p_property or (k is not null and public.sales_prop_key(p.address) = k));
end $$;
create function public.area_report_like(p_address text) returns text language sql stable security definer set search_path = public as $$
  select x.address from public.area_report_listings() x
    cross join lateral (select public.appraisal_addr_parts(public.sales_addr_fold(x.address)) l, public.appraisal_addr_parts(public.sales_addr_fold(p_address)) t) q
   where q.t->>'num' <> '' and q.t->>'num' = q.l->>'num' and q.t->>'street' <> '' and q.l->>'street' <> ''
     and (q.t->>'street' = q.l->>'street' or starts_with(q.t->>'street', (q.l->>'street') || ' ') or starts_with(q.l->>'street', (q.t->>'street') || ' '))
   order by x.created_at, x.id limit 1
$$;
create function public.area_report_settled(r public.area_reports) returns public.area_reports language plpgsql stable security definer set search_path = public as $$
begin
  if r.kind = 'buyer' and public.area_report_own(r.property_id, r.subject->>'address') then r.own_listing := true; end if;
  if r.own_listing then r.choose_by := 'floor'; r.price_low := null; r.price_high := null; end if;
  return r;
end $$;
create function public.area_report_ask(r public.area_reports) returns boolean language sql immutable security definer set search_path = public as $$
  select r.kind = 'buyer' and r.own_listing is null and coalesce(r.subject->>'address', '') <> ''
$$;
create function public.area_report_lines(r public.area_reports) returns table (id uuid, address text, suburb text, sold_on date, price integer, bedrooms integer,
  floor_m2 numeric, land_m2 numeric, days integer, kind text, photos jsonb, earlier boolean, picked boolean, ticked boolean)
language plpgsql stable security definer set search_path = public as $$
declare f numeric := public.ql_num(r.subject->'floor_m2'); lo numeric; hi numeric;
begin
  if r.choose_by = 'price' then lo := r.price_low; hi := r.price_high; else lo := f * (100 - r.floor_tol) / 100; hi := f * (100 + r.floor_tol) / 100; end if;
  return query select s.*, y.picked, y.picked and not s.id = any (r.left_out)
    from public.area_report_sales(r.suburbs) s
    cross join lateral (select coalesce(case when r.choose_by = 'price' then s.price >= lo and s.price <= hi else s.floor_m2 >= lo and s.floor_m2 <= hi end, false) picked) y
    order by s.sold_on desc, s.address collate "C", s.price, s.id;
end $$;
create function public.area_report_since(r public.area_reports) returns integer language plpgsql stable security definer set search_path = public as $$
declare had uuid[];
begin
  select c.sale_ids into had from public.area_report_copies c where c.report_id = r.id order by c.version desc limit 1;
  if not found then return null; end if;
  return (select count(*) from public.area_report_sales(r.suburbs) s where not s.id = any (had))::int;
end $$;

create function public.area_report_build(r public.area_reports) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w record; ls jsonb; units jsonb := public.area_report_units(r.suburbs); areas jsonb; c jsonb; pub jsonb; clip jsonb; rev jsonb; photos jsonb; ids uuid[]; short text; subj jsonb; nt int;
begin
  select * into w from public.report_window();
  if r.contact_id is null and r.lead_id is null and r.property_id is null then raise exception 'Start from a lead, a person or a property'; end if;
  if public.area_report_ask(r) then raise exception 'Say first whether the home is one of your own listings'; end if;
  if cardinality(r.suburbs) = 0 then raise exception 'Choose a suburb first'; end if;
  if r.choose_by = 'price' and (r.price_low is null or r.price_high is null) then raise exception 'Type your price range first'; end if;
  if r.choose_by = 'price' and r.price_low > r.price_high then raise exception 'Put the lower price first'; end if;
  if r.choose_by = 'floor' and coalesce(public.ql_num(r.subject->'floor_m2'), 0) <= 0 then
    raise exception '%', case when r.own_listing then 'This is one of your own listings, so the sales are chosen by floor area, not by price. ' else '' end || 'Add the home''s floor area first';
  end if;
  short := public.ap_suburb_name(split_part(coalesce(r.subject->>'address', ''), ',', 1));
  if r.choose_by = 'floor' and short = '' then raise exception 'Add the address of the home they are looking at first'; end if;
  select jsonb_agg(jsonb_build_object('id', l.id, 'r', jsonb_build_array(l.address, l.suburb, l.sold_on, l.price, l.bedrooms, l.floor_m2, l.land_m2, l.days, l.kind, jsonb_array_length(l.photos), l.earlier),
      'ph', l.photos, 'p', l.picked, 't', l.ticked)) into ls from public.area_report_lines(r) l;   -- newest first, the reader's own order
  if ls is null then raise exception 'No sales are on record in those suburbs over the past year'; end if;
  select count(*) into nt from jsonb_array_elements(ls) e where (e->>'t')::boolean;
  if nt > 100 then raise exception 'That picks out % sales. A report holds up to 100 photo tiles, so choose a narrower range or leave some out', nt; end if;
  select jsonb_agg(u.x || jsonb_build_object('sold', q.sold, 'homes', q.homes, 'median', case when q.homes >= 3 then q.med end, 'timed', q.timed, 'days', case when q.timed >= 3 then q.dmed end,
        'quick', case when q.timed >= 3 then q.quick end, 'low', case when q.homes >= 3 then q.lo end, 'high', case when q.homes >= 3 then q.hi end, 'sections', q.sections, 'acreage', q.acreage) order by u.o) into areas
    from jsonb_array_elements(units) with ordinality as u(x, o)
    cross join lateral (select count(*) sold, count(*) filter (where z.h) homes, round(percentile_cont(0.5) within group (order by z.p) filter (where z.h))::int med,
        count(z.d) filter (where z.h) timed, round(percentile_cont(0.5) within group (order by z.d) filter (where z.h and z.d is not null))::int dmed, count(*) filter (where z.h and z.d <= 21) quick,
        min(z.p) filter (where z.h) lo, max(z.p) filter (where z.h) hi, count(*) filter (where z.k = 'section') sections, count(*) filter (where z.k in ('acre', 'lifestyle', 'other')) acreage
      from (select (e->'r'->>3)::numeric p, (e->'r'->>7)::numeric d, e->'r'->>8 k, e->'r'->>8 = 'home' h from jsonb_array_elements(ls) e
             where lower(e->'r'->>1) in (select lower(y) from jsonb_array_elements_text(u.x->'suburbs') y)) z) q;
  subj := jsonb_strip_nulls(jsonb_build_object('address', nullif(public.ap_suburb_name(r.subject->>'address'), ''), 'short', nullif(short, ''), 'bedrooms', public.ql_num(r.subject->'bedrooms'),
      'floor_m2', public.ql_num(r.subject->'floor_m2'), 'land_m2', public.ql_num(r.subject->'land_m2')));
  pub := public.site_profile_public();
  select jsonb_build_object('path', h.path, 'still', h.still_path, 'credit', h.credit) into clip from public.header_clips h
   where h.archived_at is null order by (h.id = r.clip_id) desc nulls last, h.is_default desc, h.sort_order, h.created_at limit 1;
  select jsonb_build_object('reviewer', v.reviewer, 'rating', v.rating, 'on', v.reviewed_on, 'body', v.body) into rev from public.tim_reviews v
   where v.ticked and v.removed_at is null and v.body <> '' order by (v.id = r.review_id) desc nulls last, v.rating desc, v.reviewed_on desc, v.id limit 1;
  c := jsonb_build_object('v', 1, 'kind', r.kind, 'own_listing', coalesce(r.own_listing, false), 'for', r.for_name, 'made_on', w.to_on, 'from', w.from_on, 'to', w.to_on, 'subject', subj, 'areas', areas,
      'choose_by', r.choose_by,
      'rows', (select jsonb_agg(e.x->'r' order by e.o) from jsonb_array_elements(ls) with ordinality as e(x, o)),
      'picked', (select coalesce(jsonb_agg(e.o - 1 order by e.o) filter (where (e.x->>'p')::boolean), '[]'::jsonb) from jsonb_array_elements(ls) with ordinality as e(x, o)),
      'tiles', (select coalesce(jsonb_agg(e.o - 1 order by (lower(e.x->'r'->>1) in (select lower(y) from jsonb_array_elements_text(units->0->'suburbs') y)) desc, e.o) filter (where (e.x->>'t')::boolean), '[]'::jsonb)
                  from jsonb_array_elements(ls) with ordinality as e(x, o)),
      'review', rev,
      'contact', jsonb_build_object('name', pub->>'name', 'licence', pub->>'licence', 'phone', pub->>'phone', 'email', pub->>'email', 'photo_path', pub->>'photo_path',
        'about', jsonb_build_object('heading', left(coalesce(pub->'about'->'tim'->>'heading', ''), 120), 'body', left(coalesce(pub->'about'->'tim'->>'body', ''), 4000), 'image_path', pub->'about'->'tim'->>'image_path')))
    || case when r.choose_by = 'price' then jsonb_build_object('range', jsonb_build_object('low', r.price_low, 'high', r.price_high)) else jsonb_build_object('floor_tol', r.floor_tol) end;
  if r.kind = 'seller' then c := c || jsonb_strip_nulls(jsonb_build_object('booking', (select nullif(s.booking_url, '') from public.site_profile s where s.id))); end if;
  select coalesce(jsonb_object_agg((e.o - 1)::text, e.x->'ph') filter (where (e.x->>'t')::boolean and jsonb_array_length(e.x->'ph') > 0), '{}'::jsonb) into photos from jsonb_array_elements(ls) with ordinality as e(x, o);
  ids := array(select (e->>'id')::uuid from jsonb_array_elements(ls) e);
  return jsonb_build_object('content', c, 'media', coalesce(clip, '{}'::jsonb), 'photos', photos, 'sale_ids', to_jsonb(ids));
end $$;

create function public.area_report_mark(p_lead uuid) returns void language sql security definer set search_path = public as $$
  update public.leads l set prospective_seller_at = x.at
    from (select min(r.sent_at) at from public.area_reports r where r.lead_id = p_lead and r.kind = 'seller' and r.sent_at is not null) x
   where l.id = p_lead and l.prospective_seller_at is distinct from x.at
$$;
create function public.area_report_take(p_lead uuid, p_contact uuid, p_property uuid, p_undo timestamptz default null, p_facts boolean default false) returns void language plpgsql security definer set search_path = public as $$
begin
  for i in 1 .. 8 loop
    begin
      if p_lead is not null then perform 1 from public.leads where id = p_lead for no key update nowait; end if;
      if p_contact is not null then perform 1 from public.crm_contacts where id = p_contact for no key update nowait; end if;
      if p_contact is not null and p_undo is not null then perform 1 from public.area_reports y where y.sent_at is not null and public.person_kept(y.contact_id) = p_contact order by y.id for update nowait; end if;
      if p_property is not null and p_facts then perform 1 from public.properties where id = p_property for update nowait;
      elsif p_property is not null then perform 1 from public.properties where id = p_property for key share nowait; end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;
create function public.area_report_hold(p_id uuid) returns public.area_reports language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.area_reports where id = p_id for update;
  if r.id is null then raise exception 'That report is not there'; end if;
  return r;
end $$;
create function public.area_report_brief(r public.area_reports, p_since integer) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', r.id, 'kind', r.kind, 'status', r.status, 'for_name', r.for_name, 'contact_id', public.person_kept(r.contact_id), 'lead_id', r.lead_id, 'property_id', r.property_id,
    'started_from', r.started_from, 'address', coalesce(r.subject->>'address', ''), 'suburb', coalesce(public.area_report_units(r.suburbs)->0->>'name', ''), 'own_listing', r.own_listing, 'sent_at', r.sent_at, 'sent_how', r.sent_how,
    'created_at', r.created_at, 'made_at', c.made_at, 'version', c.version, 'changed', c.made_at is not null and r.changed_at > c.made_at, 'since', p_since,
    'price_own', coalesce(r.kind = 'buyer' and r.status <> 'off' and c.by_ = 'price', false) and (public.area_report_own(null, c.adr)
      or (c.adr = public.ap_suburb_name(r.subject->>'address') and (coalesce(r.own_listing, false) or public.area_report_own(r.property_id, r.subject->>'address')))),
    'visits', (select count(*) from public.area_report_visits v where v.report_id = r.id), 'last_visit', (select max(v.at) from public.area_report_visits v where v.report_id = r.id),
    'prospective_seller_at', (select l.prospective_seller_at from public.leads l where l.id = r.lead_id))
  from (select 1) one left join lateral (select x.made_at, x.version, x.content->>'choose_by' by_, coalesce(x.content->'subject'->>'address', '') adr from public.area_report_copies x where x.report_id = r.id order by x.version desc limit 1) c on true
$$;
create function public.area_report_state(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r public.area_reports; cid uuid; ls jsonb; n int; found_ boolean;
begin
  select * into r from public.area_reports where id = p_id;
  if r.id is null then raise exception 'That report is not there'; end if;
  r := public.area_report_settled(r);
  found_ := r.kind = 'buyer' and public.area_report_own(r.property_id, r.subject->>'address');
  cid := public.person_kept(r.contact_id);
  select count(*), coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'address', l.address, 'suburb', l.suburb, 'sold_on', l.sold_on, 'price', l.price, 'bedrooms', l.bedrooms, 'floor_m2', l.floor_m2,
      'land_m2', l.land_m2, 'kind', l.kind, 'photos', jsonb_array_length(l.photos), 'first', l.photos->>0, 'earlier', l.earlier, 'ticked', l.ticked)) filter (where l.picked), '[]'::jsonb) into n, ls from public.area_report_lines(r) l;
  return public.area_report_brief(r, public.area_report_since(r)) || jsonb_build_object(
    'subject', r.subject, 'own_found', found_, 'ask_own', public.area_report_ask(r), 'looks_like', case when r.kind = 'buyer' and not found_ then public.area_report_like(r.subject->>'address') end,
    'copy_by', (select c.content->>'choose_by' from public.area_report_copies c where c.report_id = r.id order by c.version desc limit 1), 'suburbs', to_jsonb(r.suburbs), 'units', public.area_report_units(r.suburbs), 'choose_by', r.choose_by,
    'price_low', r.price_low, 'price_high', r.price_high, 'floor_tol', r.floor_tol, 'clip_id', r.clip_id, 'review_id', r.review_id, 'left_out', to_jsonb(r.left_out), 'total', n, 'lines', ls,
    'booking_url', (select s.booking_url from public.site_profile s where s.id),
    'link', case when r.slug is not null then 'https://portal.dunnerstunner.co.nz/area/' || r.slug || '-' || public.area_report_code(r.id) end,
    'copies', (select coalesce(jsonb_agg(jsonb_build_object('version', c.version, 'made_at', c.made_at) order by c.version desc), '[]'::jsonb) from public.area_report_copies c where c.report_id = r.id),
    'visit_list', (select coalesce(jsonb_agg(jsonb_build_object('visit', v.visit, 'at', v.at, 'told_at', v.told_at) order by v.visit desc), '[]'::jsonb) from public.area_report_visits v where v.report_id = r.id),
    'lead', (select jsonb_build_object('id', l.id, 'place', l.place, 'status', l.status, 'connected_at', l.connected_at) from public.leads l where l.id = r.lead_id),
    'person', (select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'first', coalesce(nullif(c.preferred_name, ''), nullif(c.first_name, ''), split_part(coalesce(c.display_name, ''), ' ', 1)),
        'mobile', case when c.status = 'active' then (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.opted_out_at is null order by (m.kind = 'mobile') desc, m.is_primary desc, m.created_at limit 1) end,
        'email', case when c.status = 'active' and c.marketing_consent is distinct from 'opted_out' then (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.got is distinct from 'found' and m.opted_out_at is null and m.bounced_at is null
          order by m.is_primary desc, m.created_at limit 1) end) from public.crm_contacts c where c.id = cid));
end $$;

create function public.agent_area_report_new(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := coalesce(p->>'kind', 'seller'); fr text := coalesce(p->>'from', ''); i uuid; l public.leads; c public.crm_contacts; cid uuid; pid uuid; adr text := ''; subs text[] := '{}'; sb text; nm text := ''; r public.area_reports; me text;
  prev text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  me := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  begin i := (p->>'id')::uuid; exception when others then raise exception 'Start from a lead, a person or a property'; end;
  if i is null or fr not in ('lead', 'person', 'property') or k not in ('seller', 'buyer') then raise exception 'Start from a lead, a person or a property'; end if;
  perform pg_advisory_xact_lock(hashtextextended('area_report_new:' || i::text, 0));
  if fr = 'lead' then
    select * into l from public.leads where id = i;
    if l.id is null then raise exception 'Lead not found'; end if;
    if l.kind <> 'seller' then raise exception 'A buyer''s report starts from their page in People'; end if;
    cid := l.contact_id; pid := l.property_id; k := 'seller';
  elsif fr = 'property' then
    if not exists (select 1 from public.properties x where x.id = i) then raise exception 'Property not found'; end if;
    pid := i; k := 'seller';
    select * into l from public.leads x where x.property_id = i and x.kind = 'seller' and x.status = 'open' order by x.created_at desc, x.id limit 1;
    cid := coalesce(l.contact_id, (select x.contact_id from public.crm_property_links x join public.crm_contacts y on y.id = x.contact_id and y.archived_at is null
      where x.property_id = i and x.role = 'owner' and x.is_current order by x.created_at, x.id limit 1));
  else
    if not exists (select 1 from public.crm_contacts x where x.id = i) then raise exception 'Person not found'; end if;
    cid := public.person_kept(i);
    if k = 'seller' then
      select x.* into l from public.leads x where x.kind = 'seller' and x.status = 'open' and (x.contact_id = cid or exists (select 1 from public.lead_people y where y.lead_id = x.id and y.contact_id = cid)) order by x.created_at desc, x.id limit 1;
      pid := coalesce(l.property_id, (select x.property_id from public.crm_property_links x where x.contact_id = cid and x.role = 'owner' and x.is_current order by x.created_at desc, x.id limit 1));
    end if;
  end if;
  cid := public.person_kept(cid);
  select * into r from public.area_reports x where x.status = 'draft' and x.kind = k and x.lead_id is not distinct from l.id and x.contact_id is not distinct from cid
     and (k = 'buyer' or x.property_id is not distinct from pid) order by x.created_at desc limit 1;
  if r.id is not null then return public.area_report_state(r.id) || jsonb_build_object('again', true); end if;
  select * into c from public.crm_contacts where id = cid;
  if c.id is not null then nm := left(coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 120); end if;
  if pid is not null then select left(coalesce(x.address, ''), 300) into adr from public.properties x where x.id = pid; end if;
  sb := nullif(public.report_addr_suburb(adr), '');
  if sb is not null then
    select x.suburbs into prev from public.area_reports x where lower(x.suburbs[1]) = lower(sb) order by x.changed_at desc limit 1;
    subs := public.area_report_expand(coalesce(prev, array[sb]));
  elsif k = 'buyer' then
    select x.suburbs into prev from public.crm_profiles x where x.contact_id = cid and x.profile_type = 'buyer' and cardinality(x.suburbs) > 0 order by x.updated_at desc limit 1;
    begin subs := public.area_report_expand(coalesce(prev, '{}')); exception when others then subs := '{}'; end;   -- words that aren't suburbs: he chooses
  end if;
  insert into public.area_reports (kind, own_listing, contact_id, lead_id, property_id, started_from, for_name, subject, suburbs, created_by)
  values (k, case when k = 'seller' then false end, cid, l.id, pid, fr, nm, jsonb_strip_nulls(jsonb_build_object('address', nullif(adr, ''))) || case when pid is null then '{}'::jsonb else public.area_report_facts(pid) end, subs, me) returning * into r;
  return public.area_report_state(r.id);
end $$;

create function public.agent_area_report_get(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return public.area_report_state(p_id);
end $$;

create function public.agent_area_report_save(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; o public.area_reports; k text; v text; n numeric; mx numeric; a text; pk text; pid uuid;
begin
  r := public.area_report_hold(p_id); o := r;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if p ? 'at' and not p ? 'address' and (p ? 'own_listing' or p ? 'bedrooms' or p ? 'floor_m2' or p ? 'land_m2') and coalesce(p->>'at', '') is distinct from coalesce(r.subject->>'address', '') then
    raise exception 'The home was changed on another screen. Check it here, then carry on';
  end if;
  if p ? 'for_name' then r.for_name := public.lead_text(p, 'for_name', 120); end if;
  if p ? 'address' then
    a := public.lead_text(p, 'address', 300);
    if r.kind = 'seller' and r.property_id is not null then
      if a is distinct from coalesce(r.subject->>'address', '') then raise exception 'The address comes from the property'; end if;
    elsif a is distinct from coalesce(r.subject->>'address', '') then
      pid := null; pk := public.sales_prop_key(a);
      if r.kind = 'buyer' and pk is not null then select x.id into pid from public.properties x where not x.profile_only and public.sales_prop_key(x.address) = pk order by x.created_at, x.id limit 1; end if;
      r.property_id := pid; r.gave := '{}';
      if r.kind = 'buyer' then r.own_listing := null; end if;
      if coalesce(o.subject->>'address', '') <> '' then r.subject := '{}'::jsonb; r.typed := '{}'; end if;
      r.subject := (r.subject - 'address') || jsonb_strip_nulls(jsonb_build_object('address', nullif(a, ''))) || case when pid is null then '{}'::jsonb else public.area_report_facts(pid) end;
      if a <> '' and cardinality(r.suburbs) = 0 then v := nullif(public.report_addr_suburb(a), ''); if v is not null then r.suburbs := public.area_report_expand(array[v]); end if; end if;
    end if;
  end if;
  for k, mx in values ('bedrooms', 30), ('floor_m2', 5000), ('land_m2', 90000000) loop
    if p ? k then
      v := regexp_replace(public.lead_text(p, k, 20), '[, ]', '', 'g');
      if v = '' then r.subject := r.subject - k; r.typed := array_remove(r.typed, k); continue; end if;
      if v !~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' then raise exception 'Use numbers for the bedrooms, floor and land'; end if;
      n := v::numeric;
      if n <= 0 or n > mx or (k = 'bedrooms' and n <> trunc(n)) then raise exception 'Check the bedrooms, floor and land'; end if;
      if public.ql_num(r.subject->k) is distinct from n then r.subject := r.subject || jsonb_build_object(k, n); r.typed := array_remove(r.typed, k) || k; end if;
    end if;
  end loop;
  if p ? 'suburbs' then
    if jsonb_typeof(p->'suburbs') is distinct from 'array' then raise exception 'Choose a suburb'; end if;
    r.suburbs := public.area_report_expand(array(select e.x from jsonb_array_elements_text(p->'suburbs') with ordinality as e(x, i) order by e.i limit 40));
  end if;
  if p ? 'own_listing' and r.kind = 'buyer' then
    if coalesce(p->>'own_listing', '') not in ('true', 'false') then raise exception 'Say Yes or No'; end if;
    if coalesce(r.subject->>'address', '') = '' then raise exception 'Add the address of the home they are looking at first'; end if;
    r.own_listing := (p->>'own_listing')::boolean;
  end if;
  if p ? 'choose_by' then
    if p->>'choose_by' is null or p->>'choose_by' not in ('price', 'floor') then raise exception 'Choose by price or by floor area'; end if;
    if r.kind = 'seller' and p->>'choose_by' <> 'price' then raise exception 'A seller''s report is chosen by price'; end if;
    r.choose_by := p->>'choose_by';
  end if;
  foreach k in array array['price_low', 'price_high'] loop
    if p ? k then
      v := regexp_replace(public.lead_text(p, k, 20), '[$, ]', '', 'g');
      if v <> '' and (v !~ '^[0-9]{1,9}$' or v::bigint < 1) then raise exception 'Use whole dollars for the price range'; end if;
      if k = 'price_low' then r.price_low := nullif(v, '')::int; else r.price_high := nullif(v, '')::int; end if;
    end if;
  end loop;
  if p ? 'floor_tol' then
    if coalesce(p->>'floor_tol', '') not in ('10', '20', '30', '40') then raise exception 'Choose 10, 20, 30 or 40%%'; end if;
    r.floor_tol := (p->>'floor_tol')::int;
  end if;
  r := public.area_report_settled(r);   -- a home found among his listings is one, and never keeps a price range
  if p ? 'left_out' then
    if jsonb_typeof(p->'left_out') is distinct from 'array' or jsonb_array_length(p->'left_out') > 500 then raise exception 'That is too many left out'; end if;
    begin r.left_out := array(select distinct x::uuid from jsonb_array_elements_text(p->'left_out') x); exception when others then raise exception 'That sale is not there'; end;
  end if;
  begin
    if p ? 'clip_id' then r.clip_id := nullif(p->>'clip_id', '')::uuid; end if;
    if p ? 'review_id' then r.review_id := nullif(p->>'review_id', '')::uuid; end if;
  exception when invalid_text_representation then raise exception 'Choose one from the list'; end;
  if p ? 'clip_id' and r.clip_id is not null and not exists (select 1 from public.header_clips x where x.id = r.clip_id and x.archived_at is null) then raise exception 'That clip is no longer in your library'; end if;
  if p ? 'review_id' and r.review_id is not null and not exists (select 1 from public.tim_reviews x where x.id = r.review_id and x.ticked and x.removed_at is null) then raise exception 'That review is not one you have ticked'; end if;
  if to_jsonb(r) is distinct from to_jsonb(o) then
    if r.property_id is distinct from o.property_id then perform public.area_report_take(null, null, r.property_id); end if;
    update public.area_reports set kind = r.kind, property_id = r.property_id, for_name = r.for_name, subject = r.subject, typed = r.typed, gave = r.gave, own_listing = r.own_listing, suburbs = r.suburbs, choose_by = r.choose_by, price_low = r.price_low,
      price_high = r.price_high, floor_tol = r.floor_tol, left_out = r.left_out, clip_id = r.clip_id, review_id = r.review_id, changed_at = clock_timestamp() where id = r.id;
  end if;
  return public.area_report_state(r.id);
end $$;

create function public.agent_area_reports(p_contact uuid default null, p_lead uuid default null, p_property uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare rs public.area_reports[]; x public.area_reports; subs text[]; ids uuid[]; sbs text[]; had uuid[]; out jsonb := '[]'::jsonb; n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  rs := array(select r from public.area_reports r where (p_lead is null or r.lead_id = p_lead) and (p_property is null or r.property_id = p_property)
     and (p_contact is null or r.contact_id = p_contact or public.person_kept(r.contact_id) = p_contact) order by greatest(r.sent_at, r.created_at) desc, r.id limit 500);
  subs := array(select distinct y from unnest(rs) r, unnest(r.suburbs) y where r.token_hash is not null);
  if cardinality(subs) > 0 then select coalesce(array_agg(s.id), '{}'), coalesce(array_agg(lower(s.suburb)), '{}') into ids, sbs from public.area_report_sales(subs) s; end if;
  foreach x in array rs loop
    n := null;
    if x.token_hash is not null then
      select c.sale_ids into had from public.area_report_copies c where c.report_id = x.id order by c.version desc limit 1;
      select count(*) into n from unnest(ids, sbs) q(i, s) where q.s = any (select lower(y) from unnest(x.suburbs) y) and not q.i = any (had);
    end if;
    out := out || public.area_report_brief(x, n);
  end loop;
  return out;
end $$;

create function public.agent_area_suburbs() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('groups', public.report_groups(), 'suburbs', (select coalesce(jsonb_agg(jsonb_build_object('name', q.suburb, 'sold', q.n) order by q.suburb), '[]'::jsonb)
    from (select s.suburb, count(*) n from public.area_report_sales() s where coalesce(s.suburb, '') <> '' group by s.suburb) q));
end $$;

create function public.agent_area_report_preview(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r public.area_reports; s public.area_reports;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.area_reports where id = p_id;
  if r.id is null then raise exception 'That report is not there'; end if;
  s := public.area_report_settled(r);
  return (public.area_report_build(s) - 'sale_ids') || jsonb_build_object('now_own', s.choose_by is distinct from r.choose_by);
end $$;
create function public.agent_area_report_copy(p_id uuid, p_version integer default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select jsonb_build_object('version', c.version, 'made_at', c.made_at, 'content', c.content, 'media', c.media, 'photos', c.photos, 'sha256', c.sha256,
      'sealed_ok', c.sha256 = encode(extensions.digest(c.content::text, 'sha256'), 'hex'))
    from public.area_report_copies c where c.report_id = p_id and (p_version is null or c.version = p_version) order by c.version desc limit 1);
end $$;

create function public.agent_area_report_make(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; o public.area_reports; b jsonb; v int; sl text; k text; key text; had jsonb;
begin
  o := public.area_report_hold(p_id); r := public.area_report_settled(o);
  b := public.area_report_build(r);
  if to_jsonb(r) is distinct from to_jsonb(o) then
    update public.area_reports set own_listing = r.own_listing, choose_by = r.choose_by, price_low = r.price_low, price_high = r.price_high where id = r.id;
  end if;
  select coalesce(max(c.version), 0) + 1 into v from public.area_report_copies c where c.report_id = r.id;
  insert into public.area_report_copies (report_id, version, content, media, photos, sale_ids, sha256, made_by)
  values (r.id, v, b->'content', b->'media', b->'photos', array(select x::uuid from jsonb_array_elements_text(b->'sale_ids') x), encode(extensions.digest((b->'content')::text, 'sha256'), 'hex'), left(coalesce(auth.jwt()->>'email', 'agent'), 254));
  if r.token_hash is null then
    sl := lower(translate(coalesce(b->'content'->'subject'->>'short', b->'content'->'areas'->0->>'name', ''), 'āēīōūĀĒĪŌŪ', 'aeiouAEIOU'));
    sl := coalesce(nullif(btrim(left(btrim(regexp_replace(sl, '[^a-z0-9]+', '-', 'g'), '-'), 60), '-'), ''), 'dunedin');
    update public.area_reports set status = 'ready', slug = sl, token_hash = public.report_token_hash(public.area_report_code(r.id)) where id = r.id;
  end if;
  if r.property_id is not null and cardinality(r.typed) > 0 then
    perform public.area_report_take(null, null, r.property_id, null, true);
    had := public.area_report_facts(r.property_id);
    for k, key in values ('bedrooms', 'pBed'), ('floor_m2', 'pFloor'), ('land_m2', 'pLand') loop
      if k = any (r.typed) and r.subject ? k and (not had ? k or (r.gave ? k and had->k = r.gave->k and had->k is distinct from r.subject->k)) then
        perform public.agent_profile_set(r.property_id, key, to_jsonb(r.subject->>k)); r.gave := r.gave || jsonb_build_object(k, r.subject->k);
      end if;
    end loop;
    update public.area_reports set typed = '{}', gave = r.gave where id = r.id;
  end if;
  return public.area_report_state(r.id);
end $$;

create function public.agent_area_report_sent(p_id uuid, p_how text, p_on boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; cid uuid; t uuid; at_ timestamptz; wasc timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtextextended('area_report_person:' || coalesce(public.person_kept((select z.contact_id from public.area_reports z where z.id = p_id))::text, p_id::text), 0));
  r := public.area_report_hold(p_id);
  cid := public.person_kept(r.contact_id);
  if p_on then
    if r.status = 'draft' then raise exception 'Make the report first'; end if;
    if r.status = 'off' then raise exception 'The link is off. Turn it on first'; end if;
    if r.sent_at is not null then return public.area_report_state(r.id); end if;
    if p_how is null or p_how not in ('text', 'email', 'link') then raise exception 'Choose how it went'; end if;
    perform public.area_report_take(r.lead_id, cid, r.property_id);
    at_ := clock_timestamp();   -- after the locks, so of two sends to one person the later always has the later time
    if cid is not null or r.property_id is not null then
      insert into public.crm_communications (channel, direction, occurred_at, summary, source)
      values (case p_how when 'text' then 'sms' when 'email' then 'email' else 'other' end, 'out', at_,
        'Sent an area report: ' || coalesce(public.area_report_units(r.suburbs)->0->>'name', 'Dunedin') || coalesce(', for ' || nullif(split_part(coalesce(r.subject->>'address', ''), ',', 1), ''), ''), 'area_report') returning id into t;
      insert into public.crm_communication_links (communication_id, contact_id, property_id, role, matched_by, lead_id) values (t, cid, r.property_id, 'about', 'manual', r.lead_id);
    end if;
    if cid is not null then
      select c.last_contacted_at into wasc from public.crm_contacts c where c.id = cid;
      update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, at_), at_) where id = cid;
    end if;
    update public.area_reports set status = 'sent', sent_at = at_, sent_how = p_how, sent_touch = t, sent_prev = wasc where id = r.id;
  else
    if r.sent_at is null then return public.area_report_state(r.id); end if;
    perform public.area_report_take(r.lead_id, cid, r.property_id, r.sent_at);
    update public.area_reports set status = case when status = 'sent' then 'ready' else status end, sent_at = null, sent_how = null, sent_touch = null, sent_prev = null where id = r.id;
    if r.sent_touch is not null then delete from public.crm_communications where id = r.sent_touch and source = 'area_report'; end if;
    if cid is not null then
      update public.crm_contacts set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))
       where id = cid and last_contacted_at = r.sent_at;
      update public.area_reports y set sent_prev = case when y.sent_prev = r.sent_at then r.sent_prev else greatest(y.sent_prev, r.sent_prev) end
       where y.id <> r.id and y.sent_at is not null and (y.sent_prev = r.sent_at or y.sent_at > r.sent_prev) and public.person_kept(y.contact_id) = cid;
    end if;
  end if;
  if r.lead_id is not null and r.kind = 'seller' then perform public.area_report_mark(r.lead_id); end if;
  return public.area_report_state(r.id);
end $$;

create function public.agent_area_report_link(p_id uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  r := public.area_report_hold(p_id);
  if r.token_hash is null then raise exception 'Make the report first'; end if;
  update public.area_reports set status = case when not coalesce(p_on, true) then 'off' when sent_at is not null then 'sent' else 'ready' end where id = r.id;
  return public.area_report_state(r.id);
end $$;

create function public.agent_area_report_discard(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  r := public.area_report_hold(p_id);
  if r.status <> 'draft' or exists (select 1 from public.area_report_copies c where c.report_id = r.id) then raise exception 'This report has been made, so it is kept. You can turn its link off'; end if;
  delete from public.area_reports where id = r.id;
  return jsonb_build_object('ok', true);
end $$;

create function public.agent_area_booking_save(p_url text) returns jsonb language plpgsql security definer set search_path = public as $$
declare u text := btrim(coalesce(p_url, ''));
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if u <> '' and (length(u) > 300 or u !~ '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/[^[:space:]"''<>]*)?$') then raise exception 'Paste the whole link, starting with https://'; end if;
  update public.site_profile set booking_url = u where id;
  return jsonb_build_object('booking_url', u);
end $$;

create function public.area_report_by_code(p_code text) returns public.area_reports language sql stable security definer set search_path = public as $$
  select r.* from public.area_reports r where coalesce(p_code, '') ~ '^[A-Za-z0-9]{14}$' and r.token_hash = public.report_token_hash(p_code) and r.status in ('ready', 'sent')
$$;
create function public.area_report_public_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); r public.area_reports; c public.area_report_copies; v public.area_report_visits; fresh boolean := false;
begin
  if public.offer_hit_count('report_view', n, null, interval '1 hour') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  r := public.area_report_by_code(p_code);
  if r.id is not null then select * into c from public.area_report_copies x where x.report_id = r.id order by x.version desc limit 1; end if;
  if c.id is null then
    if public.offer_hit_count('report_bad', n, null, interval '1 hour') < 30 then perform public.report_hit('report_bad', n); end if;
    return jsonb_build_object('ok', false, 'reason', 'closed');
  end if;
  perform public.report_hit('report_view', n);
  perform pg_advisory_xact_lock(hashtextextended('area_report_visit:' || r.id::text, 0));
  select * into v from public.area_report_visits x where x.report_id = r.id order by x.visit desc limit 1;
  if v.id is null or v.at <= now() - interval '1 hour' then
    insert into public.area_report_visits (report_id, copy_id, visit) values (r.id, c.id, coalesce(v.visit, 0) + 1) returning * into v;
    fresh := true;
  end if;
  return jsonb_build_object('ok', true, 'version', c.version, 'content', c.content, 'media', c.media)
    || case when fresh or (v.told_at is null and v.at < now() - interval '1 minute') then jsonb_build_object('tell', jsonb_build_object('visit_id', v.id, 'visit', v.visit, 'report_id', r.id, 'name', r.for_name,
         'about', coalesce(nullif(split_part(coalesce(r.subject->>'address', ''), ',', 1), ''), public.area_report_units(r.suburbs)->0->>'name', ''), 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id))) else '{}'::jsonb end;
end $$;
create function public.area_report_public_photos(p_code text, p_net text, p_version integer, p_tiles integer[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); r public.area_reports; ph jsonb;
begin
  if public.offer_hit_count('report_photos', n, null, interval '1 hour') >= 300 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  r := public.area_report_by_code(p_code);
  if r.id is not null then select c.photos into ph from public.area_report_copies c where c.report_id = r.id and c.version = p_version; end if;
  if ph is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if coalesce(cardinality(p_tiles), 0) > 24 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  perform public.report_hit('report_photos', n);
  return jsonb_build_object('ok', true, 'photos', (select coalesce(jsonb_object_agg(x::text, ph->(x::text)), '{}'::jsonb) from (select distinct y x from unnest(p_tiles) y) q where ph ? (x::text)));
end $$;
create function public.area_report_public_told(p_visit uuid, p_error text) returns void language sql security definer set search_path = public as $$
  update public.area_report_visits set told_at = case when p_error is null then coalesce(told_at, now()) else told_at end, tell_error = left(p_error, 300) where id = p_visit
$$;

revoke all on function public.area_report_code(uuid), public.area_report_expand(text[]), public.area_report_units(text[]), public.area_report_sales(text[]), public.area_report_facts(uuid),
  public.area_report_listings(), public.area_report_own(uuid, text), public.area_report_like(text), public.area_report_settled(public.area_reports), public.area_report_ask(public.area_reports), public.area_report_lines(public.area_reports), public.area_report_since(public.area_reports), public.area_report_build(public.area_reports), public.area_report_mark(uuid),
  public.area_report_take(uuid, uuid, uuid, timestamptz, boolean), public.area_report_hold(uuid), public.area_report_brief(public.area_reports, integer), public.area_report_state(uuid), public.area_report_by_code(text)
  from public, anon, authenticated, service_role;
revoke all on function public.agent_area_report_new(jsonb), public.agent_area_report_get(uuid), public.agent_area_report_save(uuid, jsonb), public.agent_area_reports(uuid, uuid, uuid), public.agent_area_suburbs(),
  public.agent_area_report_preview(uuid), public.agent_area_report_copy(uuid, integer), public.agent_area_report_make(uuid), public.agent_area_report_sent(uuid, text, boolean), public.agent_area_report_link(uuid, boolean),
  public.agent_area_report_discard(uuid), public.agent_area_booking_save(text) from public, anon, service_role;
grant execute on function public.agent_area_report_new(jsonb), public.agent_area_report_get(uuid), public.agent_area_report_save(uuid, jsonb), public.agent_area_reports(uuid, uuid, uuid), public.agent_area_suburbs(),
  public.agent_area_report_preview(uuid), public.agent_area_report_copy(uuid, integer), public.agent_area_report_make(uuid), public.agent_area_report_sent(uuid, text, boolean), public.agent_area_report_link(uuid, boolean),
  public.agent_area_report_discard(uuid), public.agent_area_booking_save(text) to authenticated;
revoke all on function public.area_report_public_open(text, text), public.area_report_public_photos(text, text, integer, integer[]), public.area_report_public_told(uuid, text) from public, anon, authenticated;
grant execute on function public.area_report_public_open(text, text), public.area_report_public_photos(text, text, integer, integer[]), public.area_report_public_told(uuid, text) to service_role;

  -- applying it changes nothing that was there
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?area_';
  insert into rb_ck (what, ok) values ('no other function changed', x = fn0);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into x from pg_trigger where not tgisinternal and tgrelid::regclass::text !~ '^(public\.)?area_report';
  insert into rb_ck (what, ok) values ('no other trigger changed', x = trg0);
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.schemaname, z.tablename, z.policyname)) into x from pg_policies z where z.tablename !~ '^area_report';
  insert into rb_ck (what, ok) values ('no other policy changed', x = pol0);
  select md5(string_agg(z.grantee || z.table_schema || z.table_name || z.privilege_type, ',' order by z.grantee, z.table_schema, z.table_name, z.privilege_type)) into x from information_schema.role_table_grants z where z.table_schema in ('public', 'storage') and z.table_name !~ '^area_report';
  insert into rb_ck (what, ok) values ('no other grant changed', x = gr0);
  select md5(coalesce(string_agg((to_jsonb(z) - 'prospective_seller_at')::text, '|' order by z.id), '')) into x from public.leads z;
  insert into rb_ck (what, ok) select 'no lead changed, none marked', x = leads0 and not exists (select 1 from public.leads where prospective_seller_at is not null);
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into x from public.market_sales z;
  insert into rb_ck (what, ok) values ('no sale changed', x = sales0);
  insert into rb_ck (what, ok) select 'Tim''s profile as before, no booking link yet', md5((to_jsonb(z) - 'booking_url')::text) = sp0 and z.booking_url = '' from public.site_profile z where z.id;
  insert into rb_ck (what, ok) select 'row level security on all three', count(*) = 3 from pg_class where relname in ('area_reports', 'area_report_copies', 'area_report_visits') and relrowsecurity and relnamespace = 'public'::regnamespace;

  -- who may call what: a stranger and a signed-in stranger nothing; the door its three; Tim's sign-in his own
  fnx := array(select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?area_');
  insert into rb_ck (what, ok) select 'nobody signed out may call any of them', not exists (select 1 from unnest(fnx) f where has_function_privilege('anon', f, 'execute'));
  insert into rb_ck (what, ok) select 'a sign-in may call only Tim''s, which ask who it is', count(*) = 12 and bool_and(f ~ '^agent_area_') from unnest(fnx) f where has_function_privilege('authenticated', f, 'execute');
  insert into rb_ck (what, ok) select 'the door may call only its three', count(*) = 3 and bool_and(f ~ '^area_report_public_(open|photos|told)\(') from unnest(fnx) f where has_function_privilege('service_role', f, 'execute');
  insert into rb_ck (what, ok) select 'nobody may write the tables', not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) w, unnest(array['area_reports', 'area_report_copies', 'area_report_visits']) t, unnest(array['insert', 'update', 'delete', 'truncate']) d where has_table_privilege(w, 'public.' || t, d))
    and not exists (select 1 from unnest(array['area_reports', 'area_report_copies', 'area_report_visits']) t where has_table_privilege('anon', 'public.' || t, 'select') or has_table_privilege('service_role', 'public.' || t, 'select'));

  -- ── invented records ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB hill suburbs', array['Rbdale', 'Rbhill'], 'one_suburb');
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref, photos) values
    ('1 Rbvale Road', 'Rbvale', td - 20, 640000, 3, 120, 600, 10, 'Residence', 'reinz', 'rb-ar-1', '[{"path":"sales/reinz/rb/1.jpg","position":2},{"path":"sales/reinz/rb/0.jpg","position":1},{"path":"../secret.jpg","position":3}]'),
    ('2 Rbvale Road', 'Rbvale', td - 30, 655000, 3, 131, 640, 30, 'Residence', 'reinz', 'rb-ar-2', '[]'), ('3 Rbvale Road', 'Rbvale', td - 40, 990000, 5, 240, 900, null, 'Residence', 'reinz', 'rb-ar-3', '[]'),
    ('Lot 4 Rbvale Road', 'Rbvale', td - 50, 610000, null, null, 700, 90, 'Residential Section', 'reinz', 'rb-ar-4', '[]'), ('5 Rbvale Road', 'Rbvale', td - 60, 1650000, 5, 260, 21000, 50, 'Residence', 'reinz', 'rb-ar-5', '[]'),
    ('6 Rbclair Street', 'St Rbclair', td - 25, 670000, 3, 100, 500, 12, 'Residence', 'reinz', 'rb-ar-6', '[]'), ('7 Rbclair Street', 'Saint Rbclair', td - 26, 450000, 2, 80, 450, 14, 'Residence', 'reinz', 'rb-ar-7', '[]'),
    ('8 Rbhill Way', 'Rbhill', td - 27, 500000, 3, 110, 500, 14, 'Residence', 'reinz', 'rb-ar-8', '[]'), ('9 Rbdale Way', 'Rbdale', td - 28, 510000, 3, 112, 500, 14, 'Residence', 'reinz', 'rb-ar-9', '[]'),
    ('10 Rbvale Road', 'Rbvale', td - 500, 645000, 3, 120, 600, 14, 'Residence', 'reinz', 'rb-ar-old', '[]');
  select id into s1 from public.market_sales where source_ref = 'rb-ar-1'; select id into s2 from public.market_sales where source_ref = 'rb-ar-2'; select id into s3 from public.market_sales where source_ref = 'rb-ar-6';
  insert into public.properties (address) values ('10 Rbsample Street, Rbvale') returning id into p1;
  insert into public.properties (address, stage) values ('20 Rbowner Road, Saint Rbclair', 'live') returning id into p2;
  insert into public.crm_contacts (kind, display_name, first_name, status, notes) values ('person', 'Robin Rbtest', 'Robin', 'active', 'RBPRIVATE contact note') returning id into c1;
  insert into public.crm_contacts (kind, display_name, first_name, status, marketing_consent) values ('person', 'Sam Rbtest', 'Sam', 'active', 'opted_out') returning id into c2;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Pat Rbtest', 'Pat', 'active') returning id into c3;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm, is_primary, got) values (c1, 'email', 'rb-found@example.com', 'rb-found@example.com', true, 'found'), (c1, 'mobile', '029 9999 9901', '02999999901', true, 'given'),
    (c2, 'email', 'rb-sam@example.com', 'rb-sam@example.com', true, 'given'), (c3, 'email', 'rb-pat@example.com', 'rb-pat@example.com', true, 'given');
  insert into public.leads (kind, status, place, property_id, contact_id, came_from, said, notes) values ('seller', 'open', 'RBPRIVATE place', p1, c1, 'Rb letter', 'RBPRIVATE said', 'RBPRIVATE notes') returning id into l1;
  insert into public.leads (kind, status, place, contact_id, came_from) values ('buyer', 'open', '', c3, 'Rb') returning id into l2;
  insert into public.properties (address) values ('') returning id into p3;
  insert into public.leads (kind, status, place, property_id, contact_id, came_from) values ('seller', 'open', 'Rb somewhere', p3, c3, 'Rb') returning id into l3;
  insert into public.tim_reviews (profile, ref, reviewer, rating, reviewed_on, body, url, ticked, gathered_at) values ('Tim McGuire', 'rb-ar-r1', 'Rb T.', 5, td - 9, 'Rb words, exactly  as written.', 'https://example.com/rb', true, now()) returning id into v1;

  -- ── a stranger ──
  perform set_config('request.jwt.claims', stranger, true); set local role authenticated;
  select (select count(*) from public.area_reports) + (select count(*) from public.area_report_copies) + (select count(*) from public.area_report_visits) into n; reset role;
  insert into rb_ck (what, ok) values ('a signed-in stranger reads no row', n = 0);
  n := 0; foreach q in array array['agent_area_report_new(''{}'')', 'agent_area_report_get(gen_random_uuid())', 'agent_area_report_save(gen_random_uuid(), ''{}'')', 'agent_area_reports()', 'agent_area_suburbs()', 'agent_area_report_preview(gen_random_uuid())', 'agent_area_report_copy(gen_random_uuid())',
      'agent_area_report_make(gen_random_uuid())', 'agent_area_report_sent(gen_random_uuid(), ''text'')', 'agent_area_report_link(gen_random_uuid(), true)', 'agent_area_report_discard(gen_random_uuid())', 'agent_area_booking_save('''')'] loop
    begin set local role authenticated; execute 'select public.' || q; reset role; exception when others then reset role; if sqlerrm = 'Agent only' then n := n + 1; end if; end; end loop;
  insert into rb_ck (what, ok) values ('and is refused by all twelve: ' || n, n = 12);

  -- ── Tim: from a lead ──
  perform set_config('request.jwt.claims', agent, true); set local role authenticated;
  j := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l1)); r := (j->>'id')::uuid; j2 := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l1)); reset role;
  insert into rb_ck (what, ok) values ('from a lead: who, where, a seller', j->>'kind' = 'seller' and j->>'for_name' = 'Robin Rbtest' and j->>'address' = '10 Rbsample Street, Rbvale' and j->'suburbs' = '["Rbvale"]'), ('the price range starts empty, nothing suggested', j->'price_low' = 'null' and j->'price_high' = 'null' and j->'lines' = '[]'),
    ('the same draft opens again', j2->>'id' = j->>'id' and (j2->>'again')::boolean), ('a found email is never offered, the mobile is', j->'person'->'email' = 'null' and j->'person'->>'mobile' = '029 9999 9901');
  begin perform public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l2)); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('a buyer''s lead starts from People', x like 'A buyer''s report starts%');
  j := public.agent_area_report_save(r, jsonb_build_object('suburbs', jsonb_build_array('Rbvale', 'st rbclair', 'Saint Rbclair', 'Rbhill'), 'price_low', '$600,000', 'price_high', '700000', 'floor_m2', '125', 'review_id', v1));
  insert into rb_ck (what, ok) values ('St and Saint are one, a group comes whole', jsonb_array_length(j->'suburbs') = 4 and jsonb_array_length(j->'units') = 3 and j->'units'->2->>'name' = 'RB hill suburbs'), ('the count: every sale, sections too', jsonb_array_length(j->'lines') = 4 and (j->>'total')::int = 9),
    ('all start ticked', not exists (select 1 from jsonb_array_elements(j->'lines') e where not (e->>'ticked')::boolean));
  insert into rb_ck (what, ok) select 'a save puts nothing on the property', not exists (select 1 from public.property_fact_values v where v.property_id = p1);
  foreach q in array array['{"price_low":"lots"}', '{"floor_tol":"15"}', '{"choose_by":"floor"}', '{"bedrooms":"2.5"}', '{"suburbs":["<b>"]}', '{"address":"99 Rbother Street"}', '{"left_out":["x"]}', '{"clip_id":"x"}'] loop
    begin perform public.agent_area_report_save(r, q::jsonb); insert into rb_ck (what, ok) values ('refused: ' || q, false); exception when others then insert into rb_ck (what, ok) values ('refused in plain words: ' || q, sqlerrm !~ 'violates|invalid input|syntax'); end; end loop;
  perform public.agent_area_report_save(r, jsonb_build_object('left_out', jsonb_build_array(s2)));
  begin perform public.agent_area_report_sent(r, 'text'); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('not sent before it is made', x = 'Make the report first');
  b := public.agent_area_report_preview(r)->'content';
  insert into rb_ck (what, ok) select 'a preview seals nothing and is no visit', not exists (select 1 from public.area_report_copies) and not exists (select 1 from public.area_report_visits);
  j := public.agent_area_report_make(r); code := right(j->>'link', 14);
  insert into rb_ck (what, ok) values ('made: a link, not sent', j->>'status' = 'ready' and j->>'link' = 'https://portal.dunnerstunner.co.nz/area/10-rbsample-street-' || code and code ~ '^[A-Za-z0-9]{14}$');
  insert into rb_ck (what, ok) select 'made: the fact the property lacked is on its profile too', count(*) = 1 and bool_and(v.key = 'pFloor' and public.ql_num(v.value) = 125) from public.property_fact_values v where v.property_id = p1;
  insert into rb_ck (what, ok) select 'only the code''s hash is kept', to_jsonb(z)::text !~ code and z.token_hash = encode(extensions.digest(code, 'sha256'), 'hex') from public.area_reports z where z.id = r;
  select content into b from public.area_report_copies where report_id = r;
  insert into rb_ck (what, ok) values ('every sale is in the rows, the left out one too', jsonb_array_length(b->'rows') = 9 and jsonb_array_length(b->'picked') = 4 and jsonb_array_length(b->'tiles') = 3 and exists (select 1 from jsonb_array_elements(b->'rows') e where e->>0 = '2 Rbvale Road')),
    ('the left out one has no tile', not exists (select 1 from jsonb_array_elements_text(b->'tiles') t where b->'rows'->t::int->>0 = '2 Rbvale Road')), ('sections and acreage are labelled', exists (select 1 from jsonb_array_elements(b->'rows') e where e->>8 = 'section') and exists (select 1 from jsonb_array_elements(b->'rows') e where e->>8 = 'acre')),
    ('St and Saint count together, shown Saint', b->'areas'->1->>'name' ~ '^Saint' and (b->'areas'->1->>'sold')::int = 2), ('medians: homes on residential sections, three or more', (b->'areas'->0->>'median')::int = 655000 and (b->'areas'->0->>'homes')::int = 3 and (b->'areas'->0->>'sections')::int = 1 and (b->'areas'->0->>'acreage')::int = 1 and b->'areas'->1->'median' = 'null'),
    ('the review word for word', b->'review'->>'body' = 'Rb words, exactly  as written.'), ('older than a year is not in it', b::text !~ '10 Rbvale Road'), ('no private word reaches it', b::text !~ 'RBPRIVATE' and b::text !~* 'rb-found|029 9999' and b::text !~ r::text and b::text !~ l1::text and b::text !~ c1::text and b::text !~ s1::text),
    ('no booking link until there is one', not b ? 'booking');
  select array_agg(k order by k)::text into x from jsonb_object_keys(b) k; insert into rb_ck (what, ok) values ('only the named fields: ' || x, x = '{areas,choose_by,contact,for,from,kind,made_on,own_listing,picked,range,review,rows,subject,tiles,to,v}');
  select photos::text into x from public.area_report_copies where report_id = r; insert into rb_ck (what, ok) values ('photos: the ticked ones, in order, only our own', x = '{"' || (select e.o - 1 from jsonb_array_elements(b->'rows') with ordinality e(v, o) where e.v->>0 = '1 Rbvale Road') || '": ["sales/reinz/rb/0.jpg", "sales/reinz/rb/1.jpg"]}');

  -- ── the door ──
  select md5(string_agg(to_jsonb(z)::text, '|')) into sealed from public.area_report_copies z where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); j2 := public.area_report_public_open(code, 'rb-net-2'); reset role;
  insert into rb_ck (what, ok) values ('the link opens its report', (j->>'ok')::boolean and j->'content' = b), ('and Tim is told once', j->'tell'->>'visit' = '1' and j->'tell'->>'about' = '10 Rbsample Street'), ('a second open within the hour is the same visit', (j2->>'ok')::boolean and not j2 ? 'tell');
  insert into rb_ck (what, ok) select 'one row for it', count(*) = 1 from public.area_report_visits where report_id = r;
  set local role service_role; perform public.area_report_public_told((j->'tell'->>'visit_id')::uuid, 'Rb down'); reset role; update public.area_report_visits set at = now() - interval '5 minutes' where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); perform public.area_report_public_told((j->'tell'->>'visit_id')::uuid, null); j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('an email that failed is tried again, then no more', j->'tell'->>'visit' = '1' and not j2 ? 'tell');
  update public.area_report_visits set at = now() - interval '61 minutes' where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); reset role; insert into rb_ck (what, ok) values ('after an hour, a second visit', j->'tell'->>'visit' = '2');
  set local role service_role; j := public.area_report_public_photos(code, 'rb-net-1', 1, array[0, 1, 2, 3, 99]); j2 := public.area_report_public_photos(code, 'rb-net-1', 1, array(select generate_series(1, 25))); reset role;
  insert into rb_ck (what, ok) select 'photos of its own tiles only', count(*) = 1 from jsonb_object_keys(j->'photos'); insert into rb_ck (what, ok) values ('at most 24 a call', j2->>'reason' = 'too_many');
  n := 0; foreach q in array array['', 'x', code || 'x', overlay(code placing '0' from 3 for 1) || '', lower(code), r::text, '%%%%%%%%%%%%%%', 'abcdefghijklmn'] loop if q = code then continue; end if; set local role service_role; j := public.area_report_public_open(q, 'rb-net-3'); reset role; if j = '{"ok":false,"reason":"closed"}' then n := n + 1; end if; end loop;
  set local role service_role; j := public.area_report_public_open(null, 'rb-net-3'); reset role; insert into rb_ck (what, ok) values ('any other code opens nothing: ' || n, n >= 7 and j->>'reason' = 'closed');

  -- ── sent, and not sent after all ──
  update public.crm_contacts set last_contacted_at = now() - interval '40 days' where id = c1; select last_contacted_at into t0 from public.crm_contacts where id = c1;
  j := public.agent_area_report_sent(r, 'text');
  insert into rb_ck (what, ok) select 'sent: the lead is marked, still a lead, not connected', z.prospective_seller_at = (select w.sent_at from public.area_reports w where w.id = r) and z.status = 'open' and z.connected_at is null and z.lockedon_added_at is null from public.leads z where z.id = l1;
  insert into rb_ck (what, ok) select 'one touch, linked to lead, person and place', count(*) = 1 and bool_and(c.channel = 'sms' and c.summary = 'Sent an area report: Rbvale, for 10 Rbsample Street' and k.lead_id = l1 and k.contact_id = c1 and k.property_id = p1) from public.crm_communications c join public.crm_communication_links k on k.communication_id = c.id where c.source = 'area_report';
  perform public.agent_area_report_sent(r, 'text'); insert into rb_ck (what, ok) select 'a second tap adds nothing', count(*) = 1 from public.crm_communications where source = 'area_report';
  insert into rb_ck (what, ok) select 'nobody was made', count(*) = 3 from public.crm_contacts where display_name like '% Rbtest';
  j := public.agent_area_report_sent(r, null, false);
  insert into rb_ck (what, ok) select 'not sent after all: the mark, the touch and the date go back', z.prospective_seller_at is null and not exists (select 1 from public.crm_communications where source = 'area_report') and (select last_contacted_at from public.crm_contacts where id = c1) = t0 and j->>'status' = 'ready' from public.leads z where z.id = l1;
  perform public.agent_area_report_sent(r, 'link');

  -- ── off and on ──
  perform public.agent_area_report_link(r, false); set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); j2 := public.area_report_public_photos(code, 'rb-net-1', 1, array[0]); reset role;
  insert into rb_ck (what, ok) values ('a link turned off opens nothing, photos neither', j = '{"ok":false,"reason":"closed"}' and j2->>'reason' = 'closed'); j := public.agent_area_report_link(r, true); set local role service_role; j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('on again, the same link, still sent', (j2->>'ok')::boolean and j->>'status' = 'sent');

  -- ── a sealed copy ──
  foreach q in array array['update public.area_report_copies set made_by = ''rb'' where report_id = $1', 'update public.area_report_copies set content = content || ''{"for":"x"}'' where report_id = $1', 'delete from public.area_report_copies where report_id = $1', 'delete from public.area_reports where id = $1'] loop
    begin execute q using r; insert into rb_ck (what, ok) values ('sealed: ' || left(q, 40), false); exception when others then insert into rb_ck (what, ok) values ('sealed: ' || left(q, 40), true); end; end loop;
  begin perform public.agent_area_report_discard(r); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('a made one can''t be thrown away', x like 'This report has been made%');
  update public.market_sales set price = 641000, address = '1A Rbvale Road' where id = s1; update public.market_sales set left_out = true, left_out_by = 'rb', left_out_at = now() where id = s3;
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, property_type, source, source_ref) values ('11 Rbvale Road', 'Rbvale', td - 1, 625000, 3, 118, 600, 'Residence', 'reinz', 'rb-ar-11');
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); reset role; insert into rb_ck (what, ok) select 'a sale corrected, added or left out changes no sealed copy', j->'content' = b and md5(string_agg(to_jsonb(z)::text, '|')) = sealed from public.area_report_copies z where report_id = r;
  j := public.agent_area_report_get(r); insert into rb_ck (what, ok) values ('one sale since', (j->>'since')::int = 1);
  insert into rb_ck (what, ok) select 'the list says the same', (e->>'since')::int = 1 and (e->>'visits')::int = 2 from jsonb_array_elements(public.agent_area_reports(null, l1, null)) e where e->>'id' = r::text;
  perform public.agent_area_booking_save('https://book.example.com/rb'); begin perform public.agent_area_booking_save('javascript:alert(1)'); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('the booking link must be https', x like 'Paste the whole link%');
  j := public.agent_area_report_make(r); set local role service_role; j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('Update it: the same link, the new sales, still sent, the booking link', right(j->>'link', 14) = code and j->>'status' = 'sent' and (j->>'version')::int = 2 and (j->>'since')::int = 0 and j2->'content'->>'booking' = 'https://book.example.com/rb' and j2->'content'->'rows'->0->>0 = '11 Rbvale Road' and (j2->'content')::text !~ '6 Rbclair');
  set local role service_role; j := public.area_report_public_photos(code, 'rb-net-1', 1, array(select generate_series(0, 9))); reset role;
  select jsonb_build_object('ok', true, 'photos', z.photos) into b from public.area_report_copies z where z.report_id = r and z.version = 1; select jsonb_build_object('ok', true, 'photos', z.photos) into j from public.area_report_copies z where z.report_id = r and z.version = 2 and j = b;
  insert into rb_ck (what, ok) values ('a page left open: the photos of the copy it shows, not the newest one''s', j is not null and j <> b and j2->>'version' = '2');
  n := 0; foreach nt in array array[null, 0, -1, 3, 1000000] loop set local role service_role; if public.area_report_public_photos(code, 'rb-net-1', nt, array[0]) = '{"ok":false,"reason":"closed"}' then n := n + 1; end if; reset role; end loop; insert into rb_ck (what, ok) values ('a version it doesn''t have: closed', n = 5);
  insert into rb_ck (what, ok) select 'the first copy is untouched, both seals hold', count(*) = 2 and bool_and(sha256 = encode(extensions.digest(content::text, 'sha256'), 'hex')) and md5(max(to_jsonb(z)::text) filter (where version = 1)) = sealed from public.area_report_copies z where report_id = r;

  -- ── a buyer, from their person; then the home is one of his own listings ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c2, 'kind', 'buyer')); r2 := (j->>'id')::uuid;
  insert into rb_ck (what, ok) values ('a buyer, no home yet: nothing asked', j->'own_listing' = 'null' and not (j->>'ask_own')::boolean);
  insert into rb_ck (what, ok) values ('a buyer: floor tolerance starts at 20%', (j->>'floor_tol')::int = 20 and j->'lead_id' = 'null'), ('opted out: no email offered', j->'person'->'email' = 'null');
  j := public.agent_area_report_save(r2, '{"suburbs":["Rbvale"],"price_low":"600000","price_high":"660000","address":"88 Rbother Lane, Rbvale","floor_m2":"120"}');
  insert into rb_ck (what, ok) values ('an address: asked whether it is his listing, not decided', (j->>'ask_own')::boolean and j->'own_listing' = 'null' and j->'looks_like' = 'null');
  n := 0; begin perform public.agent_area_report_preview(r2); exception when others then if sqlerrm like 'Say first whether%' then n := n + 1; end if; end; begin perform public.agent_area_report_make(r2); exception when others then if sqlerrm like 'Say first whether%' then n := n + 1; end if; end;
  insert into rb_ck (what, ok) values ('not answered: no preview and no report', n = 2);
  j := public.agent_area_report_save(r2, '{"own_listing":false}'); insert into rb_ck (what, ok) values ('No is kept', j->'own_listing' = 'false' and not (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"choose_by":"floor"}'); insert into rb_ck (what, ok) values ('by floor area, 20% either side', jsonb_array_length(j->'lines') = 3 and (j->>'total')::int = 6);
  j := public.agent_area_report_make(r2); code2 := right(j->>'link', 14); insert into rb_ck (what, ok) values ('two reports, two codes', code2 <> code);
  set local role service_role; j2 := public.area_report_public_open(code2, 'rb-net-4'); reset role; insert into rb_ck (what, ok) values ('a buyer''s copy has no booking link; every sale is there', not j2->'content' ? 'booking' and jsonb_array_length(j2->'content'->'rows') = 6 and j2->'content'->>'for' = 'Sam Rbtest');
  perform public.agent_area_report_save(r2, '{"choose_by":"price"}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Rd"}'); insert into rb_ck (what, ok) values ('no suburb: it looks like his listing, and he is asked again', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean and j->>'choose_by' = 'price' and j->'property_id' = 'null');
  insert into rb_ck (what, ok) values ('another home: none of the last one''s facts', j->'subject' = '{"address":"20 Rbowner Rd"}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Road St Rbclair","floor_m2":"90"}'); insert into rb_ck (what, ok) values ('the suburb without its comma: the same', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"address":""}'); insert into rb_ck (what, ok) values ('no address: nothing to ask, no facts left', not (j->>'ask_own')::boolean and j->'subject' = '{}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Road, Rbvale"}'); insert into rb_ck (what, ok) values ('another suburb: the same', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"address":"2 Rbowner Road, Rbvale","bedrooms":"3","floor_m2":"110"}'); insert into rb_ck (what, ok) values ('another number is another home', j->'looks_like' = 'null' and (j->>'ask_own')::boolean);
  foreach q in array array['{"own_listing":"maybe"}', '{"own_listing":null}', '{"own_listing":""}'] loop begin perform public.agent_area_report_save(r2, q::jsonb); insert into rb_ck (what, ok) values ('only Yes or No: ' || q, false); exception when others then insert into rb_ck (what, ok) values ('only Yes or No: ' || q, sqlerrm = 'Say Yes or No'); end; end loop;
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Rd, St Rbclair"}'); insert into rb_ck (what, ok) values ('his own listing is found, however it is written', (j->>'own_listing')::boolean and (j->>'own_found')::boolean and not (j->>'ask_own')::boolean and j->'looks_like' = 'null' and not j->'subject' ? 'floor_m2' and j->>'property_id' = p2::text and j->>'choose_by' = 'floor' and j->'price_low' = 'null' and j->'price_high' = 'null');
  j := public.agent_area_report_save(r2, '{"price_low":"600000","price_high":"660000","choose_by":"price","own_listing":false,"floor_m2":"120"}');
  insert into rb_ck (what, ok) select 'a price range can''t be put on it, on the page or in the row', z.price_low is null and z.price_high is null and z.choose_by = 'floor' and z.own_listing from public.area_reports z where z.id = r2;
  begin update public.area_reports set price_low = 600000 where id = r2; x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('nor written past the functions', x ~ 'violates check');
  insert into rb_ck (what, ok) select 'how the copy on the link was chosen is known', (public.agent_area_report_get(r2)->>'copy_by') = 'floor';
  j := public.agent_area_report_make(r2); select content into b from public.area_report_copies where report_id = r2 order by version desc limit 1;
  insert into rb_ck (what, ok) values ('the copy for it: marked, no range, no booking', (b->>'own_listing')::boolean and not b ? 'range' and not b ? 'booking' and b->>'choose_by' = 'floor' and b::text !~ '660000');
  perform public.agent_area_report_sent(r2, 'link'); insert into rb_ck (what, ok) select 'a buyer''s send marks no lead', count(*) = 1 from public.leads where prospective_seller_at is not null;
  -- a listing that goes live after a price draft: found again as it is made
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c3, 'kind', 'buyer')); r3 := (j->>'id')::uuid; perform public.agent_area_report_save(r3, '{"address":"30 Rblater Road, Rbvale","suburbs":["Rbvale","Rbhill"],"own_listing":false,"price_low":"600000","price_high":"660000"}');
  j := public.agent_area_report_preview(r3); insert into rb_ck (what, ok) values ('not his listing: by price, and nothing said', j->'content' ? 'range' and not (j->>'now_own')::boolean);
  insert into public.properties (address, stage) values ('30 Rblater Road, Rbvale', 'signed');
  begin perform public.agent_area_report_preview(r3); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('now his listing, no floor area: the preview says what is needed', x like 'This is one of your own listings,%Add the home''s floor area first');
  update public.area_reports set subject = subject || '{"floor_m2":120}' where id = r3; j := public.agent_area_report_get(r3); insert into rb_ck (what, ok) values ('and the screens show it as it will be made', j->>'choose_by' = 'floor' and j->'price_low' = 'null' and (j->>'own_found')::boolean);
  j := public.agent_area_report_preview(r3); insert into rb_ck (what, ok) select 'the preview says the choice has changed, and writes nothing', (j->>'now_own')::boolean and z.price_low = 600000 from public.area_reports z where z.id = r3;
  perform public.agent_area_report_make(r3); select content, photos, media into b, j2, x from public.area_report_copies where report_id = r3; insert into rb_ck (what, ok) values ('the preview is exactly what was sealed', j->'content' = b and j->'photos' = j2 and j->>'media' = x); insert into rb_ck (what, ok) values ('signed since the draft: made by floor area', (b->>'own_listing')::boolean and not b ? 'range');

  -- ── a property, and a second send on a lead; a person joined to another ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p1)); rp := (j->>'id')::uuid; insert into rb_ck (what, ok) values ('from the property: its lead and person, the suburbs he chose last time', j->>'lead_id' = l1::text and j->>'contact_id' = c1::text and jsonb_array_length(j->'suburbs') = 3 and (j->'subject'->>'floor_m2')::numeric = 125);
  perform public.agent_area_report_save(rp, '{"price_low":"1","price_high":"2"}'); j := public.agent_area_report_make(rp); perform public.agent_area_report_sent(rp, 'email'); perform public.agent_area_report_sent(rp, null, false);
  insert into rb_ck (what, ok) select 'taking one back leaves the other''s mark', z.prospective_seller_at is not null from public.leads z where z.id = l1;
  begin perform public.agent_area_report_save(rp, '{"price_low":"9","price_high":"2"}'); perform public.agent_area_report_make(rp); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('the lower price goes first', x = 'Put the lower price first');
  j := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l3)); insert into rb_ck (what, ok) values ('no address: he chooses the suburbs', j->'suburbs' = '[]' and j->>'address' = ''); perform public.agent_area_report_discard((j->>'id')::uuid); insert into rb_ck (what, ok) select 'a draft can be thrown away', not exists (select 1 from public.area_reports where id = (j->>'id')::uuid);
  update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}') || jsonb_build_object('joined_to', c1) where id = c2; j := public.agent_area_report_get(r2); insert into rb_ck (what, ok) values ('someone joined to another: their report is on the one kept', j->>'contact_id' = c1::text and exists (select 1 from jsonb_array_elements(public.agent_area_reports(c1, null, null)) e where e->>'id' = r2::text));
  j := public.agent_area_suburbs(); insert into rb_ck (what, ok) select 'the suburb list: one Saint Rbclair', count(*) = 1 from jsonb_array_elements(j->'suburbs') e where e->>'name' ~* 'rbclair';

  -- ── the review of 25 December: a check for each rule that could be broken unseen ──
  insert into public.properties (address) values ('40 Rbkeys Road, Rbkeys') returning id into p4;
  insert into public.properties (address) values ('41 Rbkeys Road, Rbkeys') returning id into p5;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Kit Rbkeys', 'Kit', 'active') returning id into c4;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Lee Rbkeys', 'Lee', 'active') returning id into c5;
  insert into public.crm_contacts (kind, display_name, first_name, status, archived_at, custom) values ('person', 'Lee Rbkeys', 'Lee', 'archived', now(), jsonb_build_object('joined_to', c5)) returning id into c6;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Max Rbkeys', 'Max', 'active') returning id into c7;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm, is_primary, got) values (c7, 'email', 'rb-max@example.com', 'rb-max@example.com', true, 'given') returning id into m1;
  insert into public.leads (kind, status, place, property_id, contact_id, came_from) values ('seller', 'open', '40 Rbkeys Road', p4, c4, 'Rb') returning id into l4;
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref) values
    ('1 Rbkeys Road', 'Rbkeys', td - 100, 500000, 3, 100, 600, 10, 'Residence', 'reinz', 'rb-k-1'), ('2 Rbkeys Road', 'Rbkeys', td - 101, 510000, 3, 115, 600, 21, 'Residence', 'reinz', 'rb-k-2'), ('3 Rbkeys Road', 'Rbkeys', td - 102, 520000, 3, 75, 600, 22, 'Residence', 'reinz', 'rb-k-3'),
    ('4 Rbkeys Road', 'Rbkeys', td - 103, 530000, 3, 62, 600, null, 'Residence', 'reinz', 'rb-k-4'), ('5 Rbkeys Road', 'Rbkeys', td - 104, 540000, 3, 141, 600, null, 'Residence', 'reinz', 'rb-k-5'),
    ('1 Rbtwo Road', 'Rbtwo', td - 5, 400000, 3, 100, 600, 5, 'Residence', 'reinz', 'rb-t-1'), ('2 Rbtwo Road', 'Rbtwo', td - 6, 410000, 3, 100, 600, 6, 'Residence', 'reinz', 'rb-t-2'), ('3 Rbtwo Road', 'Rbtwo', td - 7, 420000, 3, 100, 600, null, 'Residence', 'reinz', 'rb-t-3'),
    ('1 Rbpair Road', 'Rbpair', td - 5, 300000, 3, 100, 600, 5, 'Residence', 'reinz', 'rb-p-1'), ('2 Rbpair Road', 'Rbpair', td - 6, 310000, 3, 100, 600, 6, 'Residence', 'reinz', 'rb-p-2');
  insert into public.market_sales (address, suburb, sold_on, price, floor_m2, property_type, source, source_ref, from_comps, past_year_in) values ('9 Rbkeys Road', 'Rbkeys', td - 3, 515000, 100, 'Residence', 'reinz', 'rb-k-9', true, false);
  insert into public.market_sales (address, suburb, sold_on, price, floor_m2, property_type, source, source_ref) select i || ' Rbmany Road', 'Rbmany', td - 9, 700000 + i, 100, 'Residence', 'reinz', 'rb-m-' || i from generate_series(1, 101) i;

  -- typed key by key, each saved: nothing on the property until the report is made, then the finished number, once
  r4 := (public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l4))->>'id')::uuid;
  foreach q in array array['{"floor_m2":"1"}', '{"floor_m2":"12"}', '{"floor_m2":"125"}', '{"land_m2":"6"}', '{"land_m2":"60"}', '{"land_m2":"600"}', '{"bedrooms":"4"}', '{"bedrooms":""}', '{"price_low":"1","price_high":"900000","suburbs":["Rbkeys","Rbtwo","Rbpair"]}'] loop perform public.agent_area_report_save(r4, q::jsonb); end loop;
  insert into rb_ck (what, ok) select 'typed slowly: no part of a number reaches the property', not exists (select 1 from public.property_fact_values v where v.property_id = p4) and not exists (select 1 from public.property_profile v where v.property_id = p4);
  j := public.agent_area_report_make(r4); insert into rb_ck (what, ok) select 'made: each fact once, whole', string_agg(v.key || '=' || (v.value #>> '{}'), ',' order by v.key) = 'pFloor=125,pLand=600' and public.area_report_facts(p4) = '{"floor_m2":125,"land_m2":600}' from public.property_fact_values v where v.property_id = p4;
  perform public.agent_profile_set(p4, 'pFloor', null); perform public.agent_area_report_make(r4); insert into rb_ck (what, ok) values ('a fact he has since cleared on the property is not put back', public.area_report_facts(p4) = '{"land_m2":600}');
  perform public.agent_profile_set(p5, 'pFloor', '"100"'); r5 := (public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p5))->>'id')::uuid; perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000","floor_m2":"100","bedrooms":"3","land_m2":"500"}');
  perform public.agent_profile_set(p5, 'pFloor', null); perform public.agent_profile_set(p5, 'pLand', '"550"'); perform public.agent_area_report_make(r5);
  insert into rb_ck (what, ok) values ('only what he typed here, only what the property still lacks', public.area_report_facts(p5) = '{"bedrooms":3,"land_m2":550}');

  -- the figures
  select content into b from public.area_report_copies where report_id = r4 order by version desc limit 1;
  insert into rb_ck (what, ok) values ('days and sold within 21 days', (b->'areas'->0->>'homes')::int = 5 and (b->'areas'->0->>'timed')::int = 3 and (b->'areas'->0->>'days')::int = 21 and (b->'areas'->0->>'quick')::int = 2 and (b->'areas'->0->>'low')::int = 500000 and (b->'areas'->0->>'high')::int = 540000),
    ('two homes with their days known: no days shown', (b->'areas'->1->>'homes')::int = 3 and (b->'areas'->1->>'median')::int = 410000 and (b->'areas'->1->>'low')::int = 400000 and b->'areas'->1->'days' = 'null' and b->'areas'->1->'quick' = 'null'),
    ('two homes: no median, low or high', (b->'areas'->2->>'homes')::int = 2 and b->'areas'->2->'median' = 'null' and b->'areas'->2->'low' = 'null' and b->'areas'->2->'high' = 'null'),
    ('a sale the library doesn''t count is not in it', b::text !~ '9 Rbkeys Road'),
    ('tiles: the main suburb first, though the others sold later', (select string_agg(b->'rows'->t.x::int->>1, ',' order by t.o) from jsonb_array_elements_text(b->'tiles') with ordinality t(x, o)) ~ '^(Rbkeys,){5}(Rbtwo|Rbpair)' and b->'rows'->0->>1 <> 'Rbkeys');
  r6 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c7, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r6, '{"floor_m2":"100","choose_by":"floor","suburbs":["Rbkeys"]}');
  j := public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys"}'); insert into rb_ck (what, ok) values ('facts typed before the first address stay', (j->'subject'->>'floor_m2')::int = 100);
  j := public.agent_area_report_save(r6, '{"address":"40 Rbkeys Rd, Rbkeys"}'); insert into rb_ck (what, ok) values ('a buyer''s home on file brings its own facts only', j->'subject' = '{"address":"40 Rbkeys Rd, Rbkeys","land_m2":600}' and j->>'property_id' = p4::text);
  perform public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys","floor_m2":"100","own_listing":false}'); x := '';
  foreach q in array array['10', '20', '30', '40'] loop x := x || jsonb_array_length(public.agent_area_report_save(r6, jsonb_build_object('floor_tol', q))->'lines') || ' '; end loop;
  insert into rb_ck (what, ok) values ('10, 20, 30 and 40% either side: ' || x, x = '1 2 3 4 ');
  perform public.agent_area_report_save(r6, '{"suburbs":["Rbmany"]}'); begin perform public.agent_area_report_make(r6); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('101 photo tiles are too many', x like 'That picks out 101 sales.%');
  perform public.agent_area_report_save(r6, jsonb_build_object('left_out', jsonb_build_array((select z.id from public.market_sales z where z.source_ref = 'rb-m-1')))); j := public.agent_area_report_make(r6); insert into rb_ck (what, ok) select 'and 100 are not', jsonb_array_length(z.content->'tiles') = 100 from public.area_report_copies z where z.report_id = r6;

  -- his email to them: given, and still good
  x := public.agent_area_report_get(r6)->'person'->>'email'; update public.crm_contact_methods set bounced_at = now() where id = m1; insert into rb_ck (what, ok) values ('an email that bounced is not offered', x = 'rb-max@example.com' and public.agent_area_report_get(r6)->'person'->'email' = 'null');
  update public.crm_contact_methods set bounced_at = null, opted_out_at = now() where id = m1; insert into rb_ck (what, ok) values ('nor one they stopped', public.agent_area_report_get(r6)->'person'->'email' = 'null'); update public.crm_contact_methods set opted_out_at = null where id = m1;

  -- the lead's mark: the first send still standing, a seller's reports only
  r5 := (public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l4))->>'id')::uuid; perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000"}'); perform public.agent_area_report_make(r5);
  update public.area_reports set lead_id = l4 where id = r6; perform public.agent_area_report_sent(r6, 'link'); insert into rb_ck (what, ok) select 'a buyer''s report never marks a lead', z.prospective_seller_at is null from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r4, 'text'); perform public.agent_area_report_sent(r5, 'text'); select z.sent_at into ta from public.area_reports z where z.id = r4; select z.sent_at into tb from public.area_reports z where z.id = r5;
  insert into rb_ck (what, ok) select 'marked from the first of two sends', ta < tb and z.prospective_seller_at = ta from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r4, null, false); insert into rb_ck (what, ok) select 'the first taken back: from the second', z.prospective_seller_at = tb from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r5, null, false); insert into rb_ck (what, ok) select 'both taken back: no mark, whatever a buyer''s report says', z.prospective_seller_at is null from public.leads z where z.id = l4;

  -- a report whose person has since been joined to another: the touch is on the one kept
  update public.area_reports set contact_id = c6 where id = r6; perform public.agent_area_report_sent(r6, null, false); update public.crm_contacts set last_contacted_at = null where id in (c5, c6); perform public.agent_area_report_sent(r6, 'link');
  insert into rb_ck (what, ok) select 'sent to someone joined to another: on the one kept', k.contact_id = c5 and (select z.last_contacted_at from public.crm_contacts z where z.id = c5) = w.sent_at and (select z.last_contacted_at from public.crm_contacts z where z.id = c6) is null
    from public.area_reports w join public.crm_communication_links k on k.communication_id = w.sent_touch where w.id = r6;
  insert into rb_ck (what, ok) values ('nobody, or nobody there any more: followed to themselves, never an error', public.person_kept(null) is null and public.person_kept('00000000-0000-4000-8000-000000000001') = '00000000-0000-4000-8000-000000000001');
  perform public.agent_area_report_sent(r6, null, false);

  -- two sends to one person (one of them under the record since joined), taken back in every order, with another touch at every place or none:
  -- after each step the last contact is the latest one still standing
  update public.area_reports set contact_id = c5, lead_id = null where id = r5; n := 0;
  foreach q in array array['a b A B', 'a b B A', 'a A b B', 'b a A B', 'b a B A', 'b B a A'] loop for i in 0 .. 5 loop
    ops := string_to_array(q, ' '); if i > 0 then ops := ops[1:i - 1] || 't'::text || ops[i:]; end if;
    t0 := now() - interval '9 days'; tt := null; ta := null; tb := null; update public.crm_contacts set last_contacted_at = t0 where id = c5;
    foreach op in array ops loop
      if op = 't' then tt := clock_timestamp(); update public.crm_contacts set last_contacted_at = tt where id = c5;
      else perform public.agent_area_report_sent(case when lower(op) = 'a' then r5 else r6 end, 'link', op = lower(op)); end if;
      select z.sent_at into ta from public.area_reports z where z.id = r5; select z.sent_at into tb from public.area_reports z where z.id = r6; select z.last_contacted_at into seen from public.crm_contacts z where z.id = c5;
      if seen is distinct from greatest(t0, tt, ta, tb) then bad := bad || array_to_string(ops, ' ') || ' at ' || op || '; '; end if;
    end loop; n := n + 1;
  end loop; end loop;
  insert into rb_ck (what, ok) values ('two sends and undos in all ' || n || ' orders: the last contact is always true' || coalesce(': ' || nullif(bad, ''), ''), n = 36 and bad = '');

  -- ── the second review ──
  -- sent under two records, joined afterwards: the later one taken back leaves the earlier one's time
  t0 := now() - interval '9 days'; update public.crm_contacts set last_contacted_at = null, archived_at = null, custom = custom - 'joined_to' where id = c6; update public.crm_contacts set last_contacted_at = null where id = c5;
  update public.area_reports set contact_id = c6 where id = r6; update public.area_reports set contact_id = c5, lead_id = null where id = r5; perform public.agent_area_report_sent(r6, 'link'); perform public.agent_area_report_sent(r5, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, null, false);
  insert into rb_ck (what, ok) select 'joined after two sends, the later taken back: the last contact is the earlier', z.last_contacted_at = w.sent_at from public.crm_contacts z, public.area_reports w where z.id = c5 and w.id = r6;
  perform public.agent_area_report_sent(r6, null, false); insert into rb_ck (what, ok) select 'and both taken back: none', z.last_contacted_at is null from public.crm_contacts z where z.id = c5;
  -- and the other ways round: a send to the one since joined still stands after the kept one's is taken back; the contact before both is never lost
  update public.crm_contacts set archived_at = null, custom = custom - 'joined_to' where id = c6; perform public.agent_area_report_sent(r5, 'link'); perform public.agent_area_report_sent(r6, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, null, false);
  insert into rb_ck (what, ok) select 'the later send, to the one joined, still stands: its time', z.last_contacted_at = w.sent_at from public.crm_contacts z, public.area_reports w where z.id = c5 and w.id = r6; perform public.agent_area_report_sent(r6, null, false);
  update public.crm_contacts set archived_at = null, custom = custom - 'joined_to' where id = c6; update public.crm_contacts set last_contacted_at = case when id = c5 then t0 end where id in (c5, c6); perform public.agent_area_report_sent(r6, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, 'link'); perform public.agent_area_report_sent(r5, null, false); perform public.agent_area_report_sent(r6, null, false);
  insert into rb_ck (what, ok) select 'both taken back: the real contact before them is kept', z.last_contacted_at = t0 from public.crm_contacts z where z.id = c5;
  -- a figure put right in the report is put right on the property, only where this report put it there and nobody has changed it since
  insert into public.properties (address) values ('42 Rbkeys Road, Rbkeys') returning id into p5; r5 := (public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p5))->>'id')::uuid;
  perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000","floor_m2":"12","land_m2":"60"}'); perform public.agent_area_report_make(r5); perform public.agent_area_report_save(r5, '{"floor_m2":"125"}'); perform public.agent_area_report_make(r5);
  insert into rb_ck (what, ok) values ('a typing slip put right goes to the property too', public.area_report_facts(p5) = '{"floor_m2":125,"land_m2":60}');
  perform public.agent_profile_set(p5, 'pLand', '"700"'); perform public.agent_area_report_save(r5, '{"land_m2":"600"}'); perform public.agent_area_report_make(r5); insert into rb_ck (what, ok) values ('but never over a figure changed on the property since', public.area_report_facts(p5) = '{"floor_m2":125,"land_m2":700}');
  -- two screens: an answer or a fact about a home that has been changed since is refused, and nothing with it is saved
  perform public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys"}'); perform public.agent_area_report_save(r6, '{"address":"20 Rbowner Rd","suburbs":["Rbkeys"]}'); n := 0;
  foreach q in array array['{"at":"5 Rbfirst Road, Rbkeys","own_listing":false}', '{"at":"5 Rbfirst Road, Rbkeys","floor_m2":"77","for_name":"Rb Wrong"}', '{"at":null,"own_listing":false}'] loop begin perform public.agent_area_report_save(r6, q::jsonb); exception when others then if sqlerrm like 'The home was changed on another screen%' then n := n + 1; end if; end; end loop;
  insert into rb_ck (what, ok) select 'the home changed on another screen: refused, whole', n = 3 and z.own_listing is null and z.for_name <> 'Rb Wrong' and not z.subject ? 'floor_m2' from public.area_reports z where z.id = r6;
  j := public.agent_area_report_save(r6, '{"at":"20 Rbowner Rd","own_listing":false,"floor_m2":"77"}'); insert into rb_ck (what, ok) values ('about the home it shows: saved', j->'own_listing' = 'false' and (j->'subject'->>'floor_m2')::int = 77);
  -- a price copy still on its link when the home becomes his listing: the list says so, until it is updated or the link is off
  perform public.agent_area_report_save(r6, '{"address":"43 Rbkeys Road, Rbkeys","floor_m2":"100","choose_by":"price","price_low":"1","price_high":"900000"}'); perform public.agent_area_report_save(r6, '{"own_listing":false}'); perform public.agent_area_report_make(r6);
  select e into j from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text; insert into public.properties (address, stage) values ('43 Rbkeys Road, Rbkeys', 'live'); select e into j2 from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  insert into rb_ck (what, ok) values ('a price copy of what is now his listing is marked on the list', j->'price_own' = 'false' and j2->'price_own' = 'true');
  perform public.agent_area_report_save(r6, '{"address":"44 Rbkeys Road, Rbkeys"}'); perform public.agent_area_report_save(r6, '{"own_listing":false,"floor_m2":"100"}');
  insert into rb_ck (what, ok) select 'and marked by the home in the copy, whatever he has chosen since', (e->>'price_own')::boolean from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  perform public.agent_area_report_make(r6); perform public.agent_area_report_save(r6, '{"own_listing":true}'); insert into rb_ck (what, ok) select 'and when he says Yes himself', (e->>'price_own')::boolean from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  perform public.agent_area_report_link(r6, false); select e into j from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text; perform public.agent_area_report_link(r6, true); perform public.agent_area_report_make(r6); select e into j2 from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  insert into rb_ck (what, ok) values ('not once the link is off, nor once it is updated', j->'price_own' = 'false' and j2->'price_own' = 'false');

  -- ── limits ──
  insert into public.offer_hits (kind, net, at) select 'report_photos', public.offer_net('rb-net-pics'), now() from generate_series(1, 299); set local role service_role; j := public.area_report_public_photos(code, 'rb-net-pics', 1, array[0]); j2 := public.area_report_public_photos(code, 'rb-net-pics', 1, array[0]); reset role;
  insert into rb_ck (what, ok) values ('300 photo calls an hour from one network', (j->>'ok')::boolean and j2->>'reason' = 'busy_network');
  insert into public.offer_hits (kind, net, at) select 'report_view', public.offer_net('rb-net-busy'), now() from generate_series(1, 120); set local role service_role; j := public.area_report_public_open(code, 'rb-net-busy'); reset role; insert into rb_ck (what, ok) values ('120 opens an hour from one network', j->>'reason' = 'busy_network');
  insert into rb_ck (what, ok) values ('the signing guard still unchanged', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534');

  select count(*) filter (where ok is true) || ' of ' || count(*) || ' checks as expected' || coalesce('; FAILED: ' || string_agg(what, '; ' order by i) filter (where ok is not true), '; none failed') into x from rb_ck;
  raise exception 'ROLLBACK %', x;
end $t$;
