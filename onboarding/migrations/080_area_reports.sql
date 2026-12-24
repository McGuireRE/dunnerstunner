-- 080: Area reports, made from a lead, a person or a property (onboarding/AREA-REPORTS-PLAN.md: Tim's decisions of 25 December 2026, 8:04am
-- NZDT). Written and tested on the local stand-in only; NOT applied. The number is settled at go-live.
--
-- Additive: three new tables, two new columns (leads.prospective_seller_at, site_profile.booking_url) and new functions. No existing
-- function, trigger, policy, check or stored row changes. Nothing here sends anything: Tim copies the link, or opens a text or an email
-- on his own phone.
--
--   area_reports         one row a report: who it is for (contact_id, lead_id, property_id: each optional, at least one when it is made),
--                        the choices (suburbs, range or floor area, the sales left out of the photo tiles, clip, review) and its state:
--                        draft (nothing made yet), ready (made, with a link), sent (Tim tapped "I've sent it"), off (the link opens nothing).
--   area_report_copies   the sealed copies: one each time Tim taps "Make the report" or "Update it". A copy never changes and is never deleted
--                        (no_change() trigger). The link shows the newest. content is exactly what the page is given; media (the header
--                        clip's path) and photos (the photo paths of the ticked sales) are beside it, for the door to sign; sale_ids are
--                        the sales it held, for "12 sales since". sha256 is of the content.
--   area_report_visits   one row a visit: every open of the link within an hour of the last recorded one is the same visit (070's rule and
--                        its advisory lock). told_at: when Tim was emailed about it.
--
-- The link: https://portal.dunnerstunner.co.nz/area/<words>-<code>. The code is 14 letters and numbers of an hmac of the row's random id with
-- the door's secret salt (068's way: never stored, worked out again when Tim copies the link); only its SHA-256 is kept.
--
-- What a report holds is public facts of sales, read only through sales_library_read (Tim's corrections, his left-out sales and one spelling
-- a suburb applied), the subject home's address, bedrooms, floor and land, a review word for word, the header clip, and his public
-- contact. area_report_build is the only maker of a copy and names every field it takes: no note, answer, first visit or other words of
-- Tim's can reach it. A buyer's copy never holds the booking link; on one of Tim's own listings it never holds a price range, and
-- the row keeps none either.
--
-- LOCK ORDER: the report's own row, then the lead, its person, the later send of that person's that an undo changes, and its place, in one
-- go without waiting (area_report_take: Tim's other taps take these in opposite orders, see 068), 8 tries, then "Busy, try again". Who takes
-- what: a save that points the report at another property takes the place; "Make the report" and "Update it" the place, for a change, when
-- there is a fact to put on its profile; "I've sent it" the lead, the person and the place; "Not sent after all" the later send too. A new
-- report takes one advisory lock for the record it starts from, and a send or its undo one for the person, before anything else, and a visit's advisory lock is taken alone.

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
  -- a price range is never kept for one of Tim's own listings, and only a buyer's report can be about one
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

-- ═══════════════ helpers (nobody may call them directly) ═══════════════
-- the link's code: 14 letters and numbers (about 83 bits), from the row's random id and the door's salt; never stored
create function public.area_report_code(p_id uuid) returns text language sql stable security definer set search_path = public as $$
  select left(regexp_replace(encode(extensions.hmac(p_id::text || ':area-report-link', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '[^A-Za-z0-9]', '', 'g'), 14)
$$;
-- suburbs as the reports spell them, one each, in the order given, with every suburb of a one-suburb group brought in beside the first of it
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
-- the suburbs as areas, the main one first: [{name, words, suburbs}]. A one-suburb group is one area; words is how a sentence says it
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
-- the year's sales in these suburbs (null: everywhere), read only through sales_library_read. The spellings, and the sales to read, are worked
-- out once here and never per sale. kind: home; acre (a home on more than half a hectare); section; lifestyle; other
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
-- the property profile's own bedrooms, floor and land area (the chosen values only)
create function public.area_report_facts(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(k.f, public.ql_num(v.value)) filter (where public.ql_num(v.value) > 0), '{}'::jsonb)
    from (values ('pBed', 'bedrooms'), ('pFloor', 'floor_m2'), ('pLand', 'land_m2')) k(key, f)
    join public.property_profile c on c.property_id = p_property and c.key = k.key join public.property_fact_values v on v.id = c.value_id
$$;
-- Tim's own listings: the property files whose agreement is countersigned, or that are on the market or under offer
create function public.area_report_listings() returns setof public.properties language sql stable security definer set search_path = public as $$
  select * from public.properties p where p.stage in ('signed', 'live', 'under_offer') and not p.profile_only
$$;
-- is this home one of them: by the property, or by its whole address, suburb and all
create function public.area_report_own(p_property uuid, p_address text) returns boolean language plpgsql stable security definer set search_path = public as $$
declare k text := public.sales_prop_key(p_address);
begin
  return exists (select 1 from public.area_report_listings() p where p.id = p_property or (k is not null and public.sales_prop_key(p.address) = k));
end $$;
-- the listing with the same number and street, whatever suburb either one has or lacks: only said beside the question, never decided by
create function public.area_report_like(p_address text) returns text language sql stable security definer set search_path = public as $$
  select x.address from public.area_report_listings() x
    cross join lateral (select public.appraisal_addr_parts(public.sales_addr_fold(x.address)) l, public.appraisal_addr_parts(public.sales_addr_fold(p_address)) t) q
   where q.t->>'num' <> '' and q.t->>'num' = q.l->>'num' and q.t->>'street' <> '' and q.l->>'street' <> ''
     and (q.t->>'street' = q.l->>'street' or starts_with(q.t->>'street', (q.l->>'street') || ' ') or starts_with(q.l->>'street', (q.t->>'street') || ' '))
   order by x.created_at, x.id limit 1
$$;
-- the choices as a copy made now would have them: a home found among his listings is one, whatever the row says, and one of his own listings
-- is chosen by floor area with no price range. The screens, the preview and "Make the report" all read a report through this
create function public.area_report_settled(r public.area_reports) returns public.area_reports language plpgsql stable security definer set search_path = public as $$
begin
  if r.kind = 'buyer' and public.area_report_own(r.property_id, r.subject->>'address') then r.own_listing := true; end if;
  if r.own_listing then r.choose_by := 'floor'; r.price_low := null; r.price_high := null; end if;
  return r;
end $$;
-- a buyer's report with an address, and Tim hasn't said yet whether the home is one of his own listings
create function public.area_report_ask(r public.area_reports) returns boolean language sql immutable security definer set search_path = public as $$
  select r.kind = 'buyer' and r.own_listing is null and coalesce(r.subject->>'address', '') <> ''
$$;
-- which of the year's sales the choices pick out: by price (the range Tim typed) or by floor area (either side of the home's own), in every
-- chosen suburb, sections and acreage included when they fit. ticked: gets a photo tile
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
-- how many sales in its suburbs have come in since the newest copy
create function public.area_report_since(r public.area_reports) returns integer language plpgsql stable security definer set search_path = public as $$
declare had uuid[];
begin
  select c.sale_ids into had from public.area_report_copies c where c.report_id = r.id order by c.version desc limit 1;
  if not found then return null; end if;
  return (select count(*) from public.area_report_sales(r.suburbs) s where not s.id = any (had))::int;
end $$;

-- the one maker of a report's content, for the preview and for a copy alike, always from area_report_settled. Every field is named here;
-- nothing else of Tim's records is read.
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
  -- each area's figures: every sale counted; the home figures only from homes on residential sections, and a median only from three or more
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
  -- the booking link is a seller's only
  if r.kind = 'seller' then c := c || jsonb_strip_nulls(jsonb_build_object('booking', (select nullif(s.booking_url, '') from public.site_profile s where s.id))); end if;
  select coalesce(jsonb_object_agg((e.o - 1)::text, e.x->'ph') filter (where (e.x->>'t')::boolean and jsonb_array_length(e.x->'ph') > 0), '{}'::jsonb) into photos from jsonb_array_elements(ls) with ordinality as e(x, o);
  ids := array(select (e->>'id')::uuid from jsonb_array_elements(ls) e);
  return jsonb_build_object('content', c, 'media', coalesce(clip, '{}'::jsonb), 'photos', photos, 'sale_ids', to_jsonb(ids));
end $$;

-- the lead's mark: the first send still standing of its seller reports (so "Not sent after all" on one never takes another's away)
create function public.area_report_mark(p_lead uuid) returns void language sql security definer set search_path = public as $$
  update public.leads l set prospective_seller_at = x.at
    from (select min(r.sent_at) at from public.area_reports r where r.lead_id = p_lead and r.kind = 'seller' and r.sent_at is not null) x
   where l.id = p_lead and l.prospective_seller_at is distinct from x.at
$$;
-- the rows of Tim's records a tap changes or points at, taken in one go without waiting (see LOCK ORDER at the top). p_undo: the time of the
-- send being taken back, whose last contact goes to a later one; p_facts: the place's profile is about to be written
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
-- the report's row, held, for a change
create function public.area_report_hold(p_id uuid) returns public.area_reports language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.area_reports where id = p_id for update;
  if r.id is null then raise exception 'That report is not there'; end if;
  return r;
end $$;
-- one report as Tim's list shows it
create function public.area_report_brief(r public.area_reports, p_since integer) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', r.id, 'kind', r.kind, 'status', r.status, 'for_name', r.for_name, 'contact_id', public.person_kept(r.contact_id), 'lead_id', r.lead_id, 'property_id', r.property_id,
    'started_from', r.started_from, 'address', coalesce(r.subject->>'address', ''), 'suburb', coalesce(public.area_report_units(r.suburbs)->0->>'name', ''), 'own_listing', r.own_listing, 'sent_at', r.sent_at, 'sent_how', r.sent_how,
    'created_at', r.created_at, 'made_at', c.made_at, 'version', c.version, 'changed', c.made_at is not null and r.changed_at > c.made_at, 'since', p_since,
    -- a copy chosen by price, still on its link, for a home that is one of his own listings now
    'price_own', coalesce(r.kind = 'buyer' and r.status <> 'off' and c.by_ = 'price', false) and (public.area_report_own(null, c.adr)
      or (c.adr = public.ap_suburb_name(r.subject->>'address') and (coalesce(r.own_listing, false) or public.area_report_own(r.property_id, r.subject->>'address')))),
    'visits', (select count(*) from public.area_report_visits v where v.report_id = r.id), 'last_visit', (select max(v.at) from public.area_report_visits v where v.report_id = r.id),
    'prospective_seller_at', (select l.prospective_seller_at from public.leads l where l.id = r.lead_id))
  from (select 1) one left join lateral (select x.made_at, x.version, x.content->>'choose_by' by_, coalesce(x.content->'subject'->>'address', '') adr from public.area_report_copies x where x.report_id = r.id order by x.version desc limit 1) c on true
$$;
-- one report as its own screens need it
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
    -- how the copy on the link was chosen: a price copy of a home since found among his listings is one to update
    'copy_by', (select c.content->>'choose_by' from public.area_report_copies c where c.report_id = r.id order by c.version desc limit 1), 'suburbs', to_jsonb(r.suburbs), 'units', public.area_report_units(r.suburbs), 'choose_by', r.choose_by,
    'price_low', r.price_low, 'price_high', r.price_high, 'floor_tol', r.floor_tol, 'clip_id', r.clip_id, 'review_id', r.review_id, 'left_out', to_jsonb(r.left_out), 'total', n, 'lines', ls,
    'booking_url', (select s.booking_url from public.site_profile s where s.id),
    'link', case when r.slug is not null then 'https://portal.dunnerstunner.co.nz/area/' || r.slug || '-' || public.area_report_code(r.id) end,
    'copies', (select coalesce(jsonb_agg(jsonb_build_object('version', c.version, 'made_at', c.made_at) order by c.version desc), '[]'::jsonb) from public.area_report_copies c where c.report_id = r.id),
    'visit_list', (select coalesce(jsonb_agg(jsonb_build_object('visit', v.visit, 'at', v.at, 'told_at', v.told_at) order by v.visit desc), '[]'::jsonb) from public.area_report_visits v where v.report_id = r.id),
    'lead', (select jsonb_build_object('id', l.id, 'place', l.place, 'status', l.status, 'connected_at', l.connected_at) from public.leads l where l.id = r.lead_id),
    -- who Tim sends it to: an email only when they gave or invited it (never one he found), not stopped, not bounced, and they can be written to
    'person', (select jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''), 'first', coalesce(nullif(c.preferred_name, ''), nullif(c.first_name, ''), split_part(coalesce(c.display_name, ''), ' ', 1)),
        'mobile', case when c.status = 'active' then (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.opted_out_at is null order by (m.kind = 'mobile') desc, m.is_primary desc, m.created_at limit 1) end,
        'email', case when c.status = 'active' and c.marketing_consent is distinct from 'opted_out' then (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.got is distinct from 'found' and m.opted_out_at is null and m.bounced_at is null
          order by m.is_primary desc, m.created_at limit 1) end) from public.crm_contacts c where c.id = cid));
end $$;

-- ═══════════════ Tim's side ═══════════════
-- a new report from a lead, a person or a property, filled from what is on record: p {from: lead|person|property, id, kind}. A draft already
-- started from the same place is opened again, never doubled: two taps at once wait for each other (the advisory lock).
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
    -- the suburbs he chose last time beside this one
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

-- the choices, saved as he goes: only the ones sent are changed. Nothing here touches the property: a box is saved while he is still typing in
-- it, so the facts he typed are only noted (typed) and go to its profile when he makes the report. Nor does it change a copy already made.
create function public.agent_area_report_save(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; o public.area_reports; k text; v text; n numeric; mx numeric; a text; pk text; pid uuid;
begin
  r := public.area_report_hold(p_id); o := r;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  -- at: the home his screen shows. The answer and the facts are about that home, so if another screen has changed it since, nothing is saved
  if p ? 'at' and not p ? 'address' and (p ? 'own_listing' or p ? 'bedrooms' or p ? 'floor_m2' or p ? 'land_m2') and coalesce(p->>'at', '') is distinct from coalesce(r.subject->>'address', '') then
    raise exception 'The home was changed on another screen. Check it here, then carry on';
  end if;
  if p ? 'for_name' then r.for_name := public.lead_text(p, 'for_name', 120); end if;
  if p ? 'address' then
    a := public.lead_text(p, 'address', 300);
    if r.kind = 'seller' and r.property_id is not null then
      if a is distinct from coalesce(r.subject->>'address', '') then raise exception 'The address comes from the property'; end if;
    elsif a is distinct from coalesce(r.subject->>'address', '') then
      -- another home starts with no facts of the one before it, and asks again whether it is his listing; facts typed before there was any
      -- address stay. A buyer's home that is one of the property files brings its own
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

-- his list, or the ones for one person, lead or property. The library is read once, however many there are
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

-- the suburbs with sales on record over the year, for the chooser: [{name, sold}]; and the groups that always go together
create function public.agent_area_suburbs() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('groups', public.report_groups(), 'suburbs', (select coalesce(jsonb_agg(jsonb_build_object('name', q.suburb, 'sold', q.n) order by q.suburb), '[]'::jsonb)
    from (select s.suburb, count(*) n from public.area_report_sales() s where coalesce(s.suburb, '') <> '' group by s.suburb) q));
end $$;

-- what the report would say now: exactly what "Make the report" would seal, sealed nowhere and never counted as a visit. now_own: his price range
-- is not used, because the home has become one of his own listings since he chose it
create function public.agent_area_report_preview(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r public.area_reports; s public.area_reports;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.area_reports where id = p_id;
  if r.id is null then raise exception 'That report is not there'; end if;
  s := public.area_report_settled(r);
  return (public.area_report_build(s) - 'sale_ids') || jsonb_build_object('now_own', s.choose_by is distinct from r.choose_by);
end $$;
-- a copy already made, as the link shows it (the newest unless he says), for Tim's own eyes: never counted as a visit
create function public.agent_area_report_copy(p_id uuid, p_version integer default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select jsonb_build_object('version', c.version, 'made_at', c.made_at, 'content', c.content, 'media', c.media, 'photos', c.photos, 'sha256', c.sha256,
      'sealed_ok', c.sha256 = encode(extensions.digest(c.content::text, 'sha256'), 'hex'))
    from public.area_report_copies c where c.report_id = p_id and (p_version is null or c.version = p_version) order by c.version desc limit 1);
end $$;

-- "Make the report" and "Update it": a new sealed copy on the same link. Whether the home is one of his own listings is looked up again now.
-- And, now that he has finished typing them, the home's facts he typed here go to its property's profile (agent_profile_set), once, and only
-- the ones it still lacks, or the ones this report itself put there and nobody has changed since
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

-- "I've sent it" (his own tap): a touch where the lead's, person's and property's touches already show, and a seller lead marked "Prospective
-- seller". "Not sent after all" (p_on false) takes both back. The lead stays a lead; nobody is made, and nothing is sent.
create function public.agent_area_report_sent(p_id uuid, p_how text, p_on boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; cid uuid; t uuid; at_ timestamptz; wasc timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  -- one send or undo at a time for a person, before any row is held: an undo looks at all their other sends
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
      -- only while nothing has been logged since; never earlier than another send still standing (one to a record since joined to this one)
      update public.crm_contacts set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))
       where id = cid and last_contacted_at = r.sent_at;
      -- the others of theirs still sent: one that would put this send's time back gets the contact before this one instead, and one sent after
      -- that contact (to a record since joined, say) remembers it too, so it is never lost
      update public.area_reports y set sent_prev = case when y.sent_prev = r.sent_at then r.sent_prev else greatest(y.sent_prev, r.sent_prev) end
       where y.id <> r.id and y.sent_at is not null and (y.sent_prev = r.sent_at or y.sent_at > r.sent_prev) and public.person_kept(y.contact_id) = cid;
    end if;
  end if;
  if r.lead_id is not null and r.kind = 'seller' then perform public.area_report_mark(r.lead_id); end if;
  return public.area_report_state(r.id);
end $$;

-- "Turn this link off" (sent to the wrong person, say), and on again
create function public.agent_area_report_link(p_id uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  r := public.area_report_hold(p_id);
  if r.token_hash is null then raise exception 'Make the report first'; end if;
  update public.area_reports set status = case when not coalesce(p_on, true) then 'off' when sent_at is not null then 'sent' else 'ready' end where id = r.id;
  return public.area_report_state(r.id);
end $$;

-- a draft can be thrown away; once a copy is made the report is kept
create function public.agent_area_report_discard(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports;
begin
  r := public.area_report_hold(p_id);
  if r.status <> 'draft' or exists (select 1 from public.area_report_copies c where c.report_id = r.id) then raise exception 'This report has been made, so it is kept. You can turn its link off'; end if;
  delete from public.area_reports where id = r.id;
  return jsonb_build_object('ok', true);
end $$;

-- Tim's booking link, typed once and put on sellers' reports made from then on ('' takes it off)
create function public.agent_area_booking_save(p_url text) returns jsonb language plpgsql security definer set search_path = public as $$
declare u text := btrim(coalesce(p_url, ''));
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if u <> '' and (length(u) > 300 or u !~ '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/[^[:space:]"''<>]*)?$') then raise exception 'Paste the whole link, starting with https://'; end if;
  update public.site_profile set booking_url = u where id;
  return jsonb_build_object('booking_url', u);
end $$;

-- ═══════════════ the door (fn/area_report_handler.ts, the service role only) ═══════════════
-- a live link's report: never a draft or one turned off
create function public.area_report_by_code(p_code text) returns public.area_reports language sql stable security definer set search_path = public as $$
  select r.* from public.area_reports r where coalesce(p_code, '') ~ '^[A-Za-z0-9]{14}$' and r.token_hash = public.report_token_hash(p_code) and r.status in ('ready', 'sent')
$$;
-- open: the newest copy with its version (the photos call sends it back), and the visit. One visit is every open within an hour of the last one recorded; two opens together are one (the advisory
-- lock). tell: what Tim's email needs, for a new visit, or for one whose email never went (a minute on)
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
-- photos: the paths of one copy's own tiles only (the door makes short-lived links), by their place in its rows. p_version: the copy the page
-- is showing, so a page left open while Tim taps "Update it" never gets another home's photos. None such on this link: closed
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
-- Tim's email about a visit went (told_at), or didn't
create function public.area_report_public_told(p_visit uuid, p_error text) returns void language sql security definer set search_path = public as $$
  update public.area_report_visits set told_at = case when p_error is null then coalesce(told_at, now()) else told_at end, tell_error = left(p_error, 300) where id = p_visit
$$;

-- ═══════════════ privileges ═══════════════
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
