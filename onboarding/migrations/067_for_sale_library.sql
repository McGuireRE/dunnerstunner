-- 067: the For-sale list (job b2, Tim, 17 December 2026: all six "yes", and "i won't be approaching relab"). One list of every home
-- for sale Tim has put on an appraisal, offered first next time he appraises nearby; marked sold when the Saturday REINZ update files
-- its sale; "Still for sale?" after 12 weeks rather than dropped. Homes come in from Relab only as Tim picks them for an appraisal, never
-- a sweep of every listing. homes.co.nz is only ever a button Tim opens himself: nothing here reads it or any listing site.
--
-- Additive only. One new table, two new nullable columns on appraisal_comps, three new triggers, new functions, and
-- agent_appraisal_new_version replaced with only the two new columns added to the comparables it copies. No existing row is written or
-- changed by applying it (no backfill: a home for sale already on an appraisal joins the list the next time its comparable is saved,
-- or when an updated version is made), no existing policy or grant changes, and nothing about signed records (signatures, fingerprints,
-- guard_signed_agreement) is touched. No sealed copy changes and appraisal_snapshot_build is not changed.
--
--   for_sale_homes          one row per home on the market: address and suburb (addr_key worked out by 054's sales_addr_key, as a sale's),
--                           listing_id (REINZ's listing number, unique when given), status offered | for_sale | sold | withdrawn, offered_for
--                           (the appraisal it was read for, only while offered: not yet picked by Tim), the listing's figures (method,
--                           price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency, ad_text), source relab |
--                           reinz | report | tim | comp, source_ref, source_url, gathered_at, photos (paths of photos already filed in
--                           appraisal_media that it can be copied from: never a second copy of a file), field_sources ({ field: { source,
--                           at, corrected } }: corrected marks Tim's corrections, which an import never overwrites), note (Tim's private
--                           note), sale_id (market_sales, set when marked sold), sold_marked_at, checked_on (the day Tim last said "Still
--                           for sale"), created_at, updated_at. At most one open row (offered or for_sale) per addr_key. RLS on: Tim
--                           (is_agent) reads; nobody writes directly; anon nothing. It is NOT market_sales: it never reaches medians, market
--                           charts, the past year's sales, the Sales library list or the DwellHub send, which all read market_sales only.
--   appraisal_comps.for_sale_id   the list row a home for sale on an appraisal belongs to (on delete set null).
--   appraisal_comps.sold_seen_at  Tim tapped "Leave it" on "has sold" for this comparable.
--   appraisal_comps_b_forsale (before insert or update on appraisal_comps; by name after 054's appraisal_comps_a_library and before 034's
--                           appraisal_comps_guard): a comparable with status listed and no for_sale_id is filed: linked to the open row with
--                           the same addr_key (an offered row becomes for_sale; the row's blanks are filled from the comparable), else a new
--                           for_sale row from its figures (source from the comparable, else comp). A linked listed comparable whose figures
--                           Tim changes (method, price, listed_on, bedrooms, bathrooms, living areas, floor and land area, cv, agency,
--                           ad_text) gives the list row the new values as his corrections. Sold and context comparables are untouched. On a
--                           sent appraisal it does nothing (034's guard then refuses the write, so nothing is left half done).
--   appraisal_media_for_sale (after insert on appraisal_media): a photo filed on a listed comparable that has a list row is recorded on that
--                           row (its path; one per file name, so a copy made for another appraisal is not recorded twice).
--   market_sales_for_sale (after insert or update of listing_id, addr_key, sold_on, address, suburb on market_sales): any open row with the same
--                           listing number, or the same addr_key where the sale's date is on or after listed_on (or the row's created_at
--                           date in New Zealand when listed_on is empty), becomes sold with sale_id and sold_marked_at. This covers the
--                           Saturday REINZ run (agent_sales_import through sales_file) and every other filing. market_sales itself is never
--                           changed.
--   Tim's functions (security definer, is_agent, revoked from public and anon, granted to authenticated):
--     agent_for_sale_list(filter)      the For-sale list page: status for_sale | to_check | sold | withdrawn | all, a search, the counts.
--     agent_for_sale_near(appraisal)   the Add panel: offered for this appraisal, then this suburb and the suburbs joined with it
--                                      (suburb_groups mode one_suburb), then the rest of the list's homes for sale; never one already on
--                                      it, and never one a pack offered for another appraisal (not on the list until Tim ticks it there).
--     agent_comp_from_for_sale(appraisal, ids)  adds listed comparables from list rows (copying their figures, linked), refused on a sent
--                                      appraisal; returns the new comparables and the photos to copy ({ comp, from }), the first only for a
--                                      listing over 12 months old (REINZ licence: all images but one gone 12 months after the listing date).
--     agent_for_sale_save(id, fields)  Tim's corrections and note, and the answers still (checked_on today), withdrawn, back.
--     agent_for_sale_offer(appraisal, pack)  an mre.comps/1 pack's homes for sale (status listed only) filed as offered for that appraisal,
--                                      or, when an open row has the same addr_key or listing number, its fields not corrected by Tim
--                                      updated and reported as known. Nothing reaches the appraisal without Tim's tick.
--     agent_for_sale_needs()           Needs you: on draft (not sent) appraisals, each listed comparable whose list row has sold, until
--                                      "Leave it" or the swap, with the sale's date and price from sales_library_read.
--     agent_comp_for_sale_swap(comp)   "Show it as a recent sale": status sold, linked to the sale (sale_id); position and Tim's wording kept;
--                                      054's linked-comparable rule then takes the figures from the library. Refused on a sent appraisal.
--     agent_comp_sold_seen(comp)       "Leave it".
--   Internal (nobody may call): for_sale_src, for_sale_photos, for_sale_json, appraisal_comp_for_sale, appraisal_media_for_sale,
--                           market_sales_for_sale.
--   agent_appraisal_new_version (066, replaced)  copies for_sale_id and sold_seen_at with the other columns. Everything else character
--                           for character as live (066's text; body md5 9e0bd5320534e025ce64bf2ccf3d7324, read on live with a SELECT on
--                           17 December 2026, equal to the local stand-in chain's).
--
-- Checked and NOT changed:
--   guard_appraisal_comp (034)  a sent appraisal's comparables stay locked, whatever the column (the two new ones too). Live body md5
--                               ce7e43d02e4c18f3fee89a6c25ca8e11 (17 December 2026), as the chain's.
--   appraisal_snapshot_build (066)  builds each sealed comparable from named keys only, so neither new column is ever sealed. Not changed
--                               (live body md5 43372a2ceff559e1019a6612ae256cd0, as the chain's; the rollback test checks it is unchanged).
--   appraisal_comp_library (054)  files sold comparables only, and a linked one takes the library's figures: the swap relies on it as is.
--   sales_file and agent_sales_import (062)  unchanged; the new trigger on market_sales reads what they write.
--   agent_comps_import (042), agent_comp_from_sale (054), agent_comps_order (034): they name their columns, so the new columns take their
--                               defaults; a listed comparable they add is filed by the new trigger.

-- ═══════════════ the list ═══════════════
create table public.for_sale_homes (
  id uuid primary key default gen_random_uuid(),
  address text not null check (length(btrim(address)) between 3 and 300),
  suburb text not null default '' check (length(suburb) <= 100),
  addr_key text generated always as (public.sales_addr_key(address, suburb)) stored,
  listing_id text check (length(btrim(listing_id)) between 1 and 200),
  status text not null default 'for_sale' check (status in ('offered', 'for_sale', 'sold', 'withdrawn')),
  offered_for uuid references public.appraisal_views(id) on delete set null,
  method text not null default '' check (length(method) <= 100),
  price integer check (price > 0 and price < 1000000000),
  listed_on date,
  bedrooms integer check (bedrooms between 0 and 50),
  bathrooms numeric(4,1) check (bathrooms between 0 and 50),
  living_areas smallint check (living_areas between 0 and 9),
  floor_m2 numeric(10,1) check (floor_m2 > 0 and floor_m2 < 100000),
  land_m2 numeric(12,1) check (land_m2 > 0 and land_m2 < 100000000),
  cv integer check (cv > 0 and cv < 1000000000),
  agency text not null default '' check (length(agency) <= 150),
  ad_text text not null default '' check (length(ad_text) <= 8000),
  source text not null default 'comp' check (source in ('relab', 'reinz', 'report', 'tim', 'comp')),
  source_ref text check (length(source_ref) between 1 and 200),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000),
  gathered_at timestamptz,
  photos jsonb not null default '[]'::jsonb check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 30),
  field_sources jsonb not null default '{}'::jsonb check (jsonb_typeof(field_sources) = 'object'),
  note text not null default '' check (length(note) <= 4000),
  sale_id uuid references public.market_sales(id) on delete set null,
  sold_marked_at timestamptz,
  checked_on date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint for_sale_homes_offered_check check (offered_for is null or status = 'offered')
);
comment on table public.for_sale_homes is 'Homes on the market Tim has put on an appraisal (or that were read for one), one row each. Not market_sales: never in medians, market figures, the past year''s sales, the Sales library or the DwellHub send.';
create unique index for_sale_homes_open_key on public.for_sale_homes (addr_key) where status in ('offered', 'for_sale') and addr_key is not null;
create unique index for_sale_homes_listing_key on public.for_sale_homes (listing_id) where listing_id is not null;
create index for_sale_homes_status_idx on public.for_sale_homes (status);
create index for_sale_homes_offered_idx on public.for_sale_homes (offered_for) where offered_for is not null;
create index for_sale_homes_sale_idx on public.for_sale_homes (sale_id) where sale_id is not null;
create trigger for_sale_homes_touch before update on public.for_sale_homes for each row execute function public.touch_updated();
alter table public.for_sale_homes enable row level security;
create policy for_sale_homes_agent_read on public.for_sale_homes for select to authenticated using (public.is_agent());
revoke all on public.for_sale_homes from anon;
revoke insert, update, delete, truncate, trigger, references on public.for_sale_homes from authenticated;

-- ═══════════════ the comparables' two new columns ═══════════════
alter table public.appraisal_comps add column for_sale_id uuid references public.for_sale_homes(id) on delete set null;
alter table public.appraisal_comps add column sold_seen_at timestamptz;
create index appraisal_comps_for_sale_idx on public.appraisal_comps (for_sale_id) where for_sale_id is not null;
comment on column public.appraisal_comps.for_sale_id is 'A home for sale: its row in the For-sale list (for_sale_homes). Tim only: never sealed.';
comment on column public.appraisal_comps.sold_seen_at is 'Tim tapped "Leave it" when its For-sale list row was marked sold. Tim only: never sealed.';

-- (internal) a comparable's source as the list writes it
create function public.for_sale_src(p text) returns text language sql immutable set search_path = public as $$
  select case when p in ('relab', 'reinz', 'tim') then p else 'comp' end
$$;

-- (internal) the photos a row can be copied from: each recorded path still filed in appraisal_media (else a photo of the same file name on
-- another comparable linked to the row), in the order recorded; only the first once the listing is over 12 months old (REINZ licence)
create function public.for_sale_photos(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  with h as (select * from public.for_sale_homes where id = p_id),
  p as (select e.v #>> '{}' path, e.o from h, jsonb_array_elements(h.photos) with ordinality as e(v, o) where jsonb_typeof(e.v) = 'string'),
  r as (select p.o, coalesce((select m.path from public.appraisal_media m where m.path = p.path),
      (select m.path from public.appraisal_media m join public.appraisal_comps c on c.id = m.comp_id
        where c.for_sale_id = p_id and m.path like '%/' || replace(replace(regexp_replace(p.path, '^.*/', ''), '%', '\%'), '_', '\_') order by m.created_at, m.id limit 1)) path from p),
  ok as (select r.path, r.o, row_number() over (order by r.o) n from r where r.path is not null)
  select coalesce(jsonb_agg(ok.path order by ok.o), '[]'::jsonb) from ok, h
   where ok.n = 1 or coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= ((now() at time zone 'Pacific/Auckland')::date - interval '12 months')::date
$$;

-- (internal) one row as Tim's screens draw it: days on the market, how many appraisals it is on, Still for sale? (ask), the sale when sold
create function public.for_sale_json(h public.for_sale_homes) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; s record; sale jsonb; days int;
begin
  if h.sale_id is not null then
    select x.id, x.sold_on, x.price, x.address, x.suburb, x.source, x.from_comps into s from public.sales_library_read('tim', array[h.sale_id]) x;
    if found then sale := jsonb_build_object('id', s.id, 'sold_on', s.sold_on, 'price', s.price, 'address', s.address, 'suburb', s.suburb, 'source', s.source, 'from_comps', s.from_comps); end if;
  end if;
  days := case when h.listed_on is null then null when h.status = 'sold' then case when sale is not null then greatest(0, (sale->>'sold_on')::date - h.listed_on) end
    when h.status in ('offered', 'for_sale') then greatest(0, td - h.listed_on) end;
  return jsonb_build_object('id', h.id, 'address', h.address, 'suburb', h.suburb, 'status', h.status, 'listing_id', h.listing_id, 'offered_for', h.offered_for,
    'method', h.method, 'price', h.price, 'listed_on', h.listed_on, 'bedrooms', h.bedrooms, 'bathrooms', h.bathrooms, 'living_areas', h.living_areas,
    'floor_m2', h.floor_m2, 'land_m2', h.land_m2, 'cv', h.cv, 'agency', h.agency, 'ad_text', h.ad_text, 'source', h.source, 'source_url', h.source_url,
    'gathered_at', h.gathered_at, 'note', h.note, 'checked_on', h.checked_on, 'created_at', h.created_at, 'sold_marked_at', h.sold_marked_at,
    'corrected', (select coalesce(jsonb_agg(k order by k), '[]'::jsonb) from jsonb_each(h.field_sources) f(k, v) where f.v->>'corrected' = 'true'),
    'days', days, 'new', h.status = 'offered',
    'ask', h.status = 'for_sale' and td - greatest(h.listed_on, h.checked_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= 84,
    'appraisals', (select count(distinct c.appraisal_id) from public.appraisal_comps c where c.for_sale_id = h.id),
    'photos_n', jsonb_array_length(public.for_sale_photos(h.id)), 'sale', sale);
end $$;

-- ═══════════════ filing a home for sale from a comparable (before insert or update on appraisal_comps) ═══════════════
create function public.appraisal_comp_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; f public.for_sale_homes; fid uuid; fs jsonb; at_ timestamptz := now(); ch boolean := false; pth text;
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it (and so undoes anything done here)
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if new.status <> 'listed' then return new; end if;
  if new.for_sale_id is null then
    k := public.sales_addr_key(new.address, new.suburb);
    if k is not null then select * into f from public.for_sale_homes where addr_key = k and status in ('offered', 'for_sale') for update; end if;
    if k is not null and f.id is not null then
      -- the open row with the same address: an offered one becomes Tim's; its blanks are filled from the comparable, nothing else changes
      update public.for_sale_homes set status = 'for_sale', offered_for = null,
          method = case when method = '' then new.method else method end, price = coalesce(price, new.price), listed_on = coalesce(listed_on, new.listed_on),
          bedrooms = coalesce(bedrooms, new.bedrooms), bathrooms = coalesce(bathrooms, new.bathrooms), living_areas = coalesce(living_areas, new.living_areas),
          floor_m2 = coalesce(floor_m2, new.floor_m2), land_m2 = coalesce(land_m2, new.land_m2), cv = coalesce(cv, new.cv),
          agency = case when agency = '' then new.agency else agency end, ad_text = case when ad_text = '' then new.ad_text else ad_text end,
          source_url = coalesce(source_url, new.source_url)
        where id = f.id;
      fid := f.id;
    else
      select coalesce(jsonb_object_agg(q.key, jsonb_build_object('source', public.for_sale_src(new.source), 'at', coalesce(new.gathered_at, at_))), '{}'::jsonb) into fs
        from jsonb_each(jsonb_strip_nulls(jsonb_build_object('method', nullif(new.method, ''), 'price', new.price, 'listed_on', new.listed_on, 'bedrooms', new.bedrooms,
          'bathrooms', new.bathrooms, 'living_areas', new.living_areas, 'floor_m2', new.floor_m2, 'land_m2', new.land_m2, 'cv', new.cv,
          'agency', nullif(new.agency, ''), 'ad_text', nullif(new.ad_text, '')))) q;
      insert into public.for_sale_homes (address, suburb, status, method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency, ad_text,
          source, source_ref, source_url, gathered_at, field_sources)
        values (new.address, new.suburb, 'for_sale', new.method, new.price, new.listed_on, new.bedrooms, new.bathrooms, new.living_areas, new.floor_m2, new.land_m2, new.cv,
          new.agency, new.ad_text, public.for_sale_src(new.source), new.source_ref, new.source_url, new.gathered_at, fs)
        returning id into fid;
    end if;
    new.for_sale_id := fid;
    -- photos this comparable already has (an existing comparable saved again) are recorded on the row
    if tg_op = 'UPDATE' then
      for pth in select m.path from public.appraisal_media m where m.comp_id = new.id order by m.cover desc, m.position, m.created_at, m.id loop
        update public.for_sale_homes h set photos = h.photos || jsonb_build_array(pth)
         where h.id = fid and jsonb_array_length(h.photos) < 30
           and not exists (select 1 from jsonb_array_elements_text(h.photos) y where regexp_replace(y, '^.*/', '') = regexp_replace(pth, '^.*/', ''));
      end loop;
    end if;
    return new;
  end if;
  -- a linked home for sale whose figures Tim changed: the list keeps his correction for next time
  if tg_op = 'UPDATE' and old.for_sale_id is not distinct from new.for_sale_id and old.status = 'listed' then
    select * into f from public.for_sale_homes where id = new.for_sale_id for update;
    if not found then return new; end if;
    fs := f.field_sources;
    if new.method is distinct from old.method then f.method := new.method; fs := fs || jsonb_build_object('method', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.price is distinct from old.price then f.price := new.price; fs := fs || jsonb_build_object('price', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.listed_on is distinct from old.listed_on then f.listed_on := new.listed_on; fs := fs || jsonb_build_object('listed_on', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.bedrooms is distinct from old.bedrooms then f.bedrooms := new.bedrooms; fs := fs || jsonb_build_object('bedrooms', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.bathrooms is distinct from old.bathrooms then f.bathrooms := new.bathrooms; fs := fs || jsonb_build_object('bathrooms', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.living_areas is distinct from old.living_areas then f.living_areas := new.living_areas; fs := fs || jsonb_build_object('living_areas', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.floor_m2 is distinct from old.floor_m2 then f.floor_m2 := new.floor_m2; fs := fs || jsonb_build_object('floor_m2', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.land_m2 is distinct from old.land_m2 then f.land_m2 := new.land_m2; fs := fs || jsonb_build_object('land_m2', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.cv is distinct from old.cv then f.cv := new.cv; fs := fs || jsonb_build_object('cv', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.agency is distinct from old.agency then f.agency := new.agency; fs := fs || jsonb_build_object('agency', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if new.ad_text is distinct from old.ad_text then f.ad_text := new.ad_text; fs := fs || jsonb_build_object('ad_text', jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true)); ch := true; end if;
    if ch then
      update public.for_sale_homes set method = f.method, price = f.price, listed_on = f.listed_on, bedrooms = f.bedrooms, bathrooms = f.bathrooms, living_areas = f.living_areas,
          floor_m2 = f.floor_m2, land_m2 = f.land_m2, cv = f.cv, agency = f.agency, ad_text = f.ad_text, field_sources = fs
        where id = f.id;
    end if;
  end if;
  return new;
end $$;
-- named to run after appraisal_comps_a_library (054) and before appraisal_comps_guard (034), which then checks the comparable as stored
create trigger appraisal_comps_b_forsale before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_for_sale();

-- ═══════════════ a photo filed on a home for sale is recorded on its list row (after insert on appraisal_media) ═══════════════
create function public.appraisal_media_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
declare fid uuid;
begin
  if new.comp_id is null then return null; end if;
  select c.for_sale_id into fid from public.appraisal_comps c where c.id = new.comp_id and c.status = 'listed';
  if fid is null then return null; end if;
  -- one path per file name: a copy made for another appraisal keeps its file name, so it is never recorded twice
  update public.for_sale_homes h set photos = h.photos || jsonb_build_array(new.path)
   where h.id = fid and jsonb_array_length(h.photos) < 30
     and not exists (select 1 from jsonb_array_elements_text(h.photos) y where regexp_replace(y, '^.*/', '') = regexp_replace(new.path, '^.*/', ''));
  return null;
end $$;
create trigger appraisal_media_for_sale after insert on public.appraisal_media for each row execute function public.appraisal_media_for_sale();

-- ═══════════════ a sale filed into the library marks the home sold (after insert or update on market_sales) ═══════════════
create function public.market_sales_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.for_sale_homes h set status = 'sold', offered_for = null, sale_id = new.id, sold_marked_at = now()
   where h.status in ('offered', 'for_sale')
     and ((new.listing_id is not null and h.listing_id = new.listing_id)
       or (new.addr_key is not null and h.addr_key = new.addr_key
           and new.sold_on >= coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date)));
  return null;   -- market_sales itself is never changed
end $$;
create trigger market_sales_for_sale after insert or update of listing_id, addr_key, sold_on, address, suburb on public.market_sales
  for each row execute function public.market_sales_for_sale();

revoke all on function public.for_sale_src(text), public.for_sale_photos(uuid), public.for_sale_json(public.for_sale_homes), public.appraisal_comp_for_sale(),
  public.appraisal_media_for_sale(), public.market_sales_for_sale() from public, anon, authenticated;

-- ═══════════════ Tim's functions ═══════════════
-- the For-sale list page: { counts: { for_sale, sold, to_check, withdrawn }, total, rows } (never the offered rows: not his until picked)
create function public.agent_for_sale_list(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; st text; q text; rows_ jsonb; cnt jsonb; tot bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  st := coalesce(nullif(lower(btrim(coalesce(f->>'status', ''))), ''), 'for_sale');
  if st not in ('for_sale', 'to_check', 'sold', 'withdrawn', 'all') then raise exception 'Choose For sale, To check, Sold, Withdrawn or All'; end if;
  q := lower(btrim(coalesce(f->>'q', '')));
  with j as (select public.for_sale_json(h) x from public.for_sale_homes h where h.status <> 'offered')
  select jsonb_build_object('for_sale', count(*) filter (where x->>'status' = 'for_sale'), 'sold', count(*) filter (where x->>'status' = 'sold'),
      'to_check', count(*) filter (where (x->>'ask')::boolean), 'withdrawn', count(*) filter (where x->>'status' = 'withdrawn')),
    count(*) filter (where (st = 'all' or (st = 'to_check' and (x->>'ask')::boolean) or x->>'status' = st) and (q = '' or position(q in lower((x->>'address') || ' ' || (x->>'suburb'))) > 0)),
    coalesce(jsonb_agg(x order by (x->>'ask')::boolean desc, x->>'status' = 'for_sale' desc, x->>'listed_on' desc nulls last, x->>'address' collate "C", x->>'id')
      filter (where (st = 'all' or (st = 'to_check' and (x->>'ask')::boolean) or x->>'status' = st) and (q = '' or position(q in lower((x->>'address') || ' ' || (x->>'suburb'))) > 0)), '[]'::jsonb)
    into cnt, tot, rows_ from j;
  return jsonb_build_object('status', st, 'counts', cnt, 'total', tot, 'rows', (select coalesce(jsonb_agg(e order by o), '[]'::jsonb) from jsonb_array_elements(rows_) with ordinality as z(e, o) where o <= 300));
end $$;

-- the Add panel on the Comparables screen: offered for this appraisal first, then this suburb and the suburbs joined with it as one,
-- then the rest of the open rows; never a row already on this appraisal. Each row: near ('here', 'suburb' or 'other') and new.
create function public.agent_for_sale_near(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a public.appraisal_views; sub text; subs text[]; rows_ jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  sub := public.ap_suburb_name(coalesce(nullif(btrim(coalesce(a.setup->>'suburb', '')), ''), public.appraisal_addr_parts(coalesce(a.address, ''))->>'suburb', ''));
  subs := case when sub = '' then '{}'::text[] else public.appraisal_joined_suburbs(sub) end;
  with o as (select h.id, case when h.offered_for = a.id then 0 when lower(public.ap_suburb_name(h.suburb)) = any (select lower(z) from unnest(subs) z) then 1 else 2 end g
      from public.for_sale_homes h
     where (h.status = 'for_sale' or (h.status = 'offered' and h.offered_for = a.id))
       and not exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id)),
  t as (select o.id, o.g from o join public.for_sale_homes h on h.id = o.id order by o.g, h.listed_on desc nulls last, h.address collate "C", h.id limit 80)
  select coalesce(jsonb_agg(public.for_sale_json(h) || jsonb_build_object('near', case t.g when 0 then 'here' when 1 then 'suburb' else 'other' end,
      'appraisals', (select count(distinct c.appraisal_id) from public.appraisal_comps c where c.for_sale_id = h.id and c.appraisal_id <> a.id))
      order by t.g, h.listed_on desc nulls last, h.address collate "C", h.id), '[]'::jsonb) into rows_
    from t join public.for_sale_homes h on h.id = t.id;
  return jsonb_build_object('appraisal_id', a.id, 'suburb', sub, 'suburbs', to_jsonb(subs), 'rows', rows_);
end $$;

-- "Use these": each ticked row added as a home for sale (status listed), its figures copied and linked; the photos to copy returned
create function public.agent_comp_from_for_sale(p_appraisal uuid, p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; h public.for_sale_homes; pos int; cid uuid; out_ jsonb := '[]'::jsonb; media jsonb := '[]'::jsonb; skipped jsonb := '[]'::jsonb; i uuid; m text; ph jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal for update;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if p_ids is null or cardinality(p_ids) = 0 then raise exception 'Tick a home first'; end if;
  if cardinality(p_ids) > 40 then raise exception 'At most 40 homes at once'; end if;
  select coalesce(max(position), 0) into pos from public.appraisal_comps where appraisal_id = a.id;
  foreach i in array p_ids loop
    select * into h from public.for_sale_homes where id = i for update;
    if not found then skipped := skipped || jsonb_build_object('id', i, 'why', 'That home isn''t on the list'); continue; end if;
    if h.status not in ('offered', 'for_sale') then skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', case h.status when 'sold' then 'It has sold' else 'You marked it withdrawn' end); continue; end if;
    if exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id) then skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', 'It is already on this appraisal'); continue; end if;
    -- a method the wording guard would refuse is left out (the guard would otherwise refuse the whole comparable)
    m := case when public.appraisal_wording_problem(to_jsonb(h.method)) = '' then h.method else '' end;
    pos := pos + 1;
    insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv,
        agency, ad_text, source, source_url, gathered_at, for_sale_id)
      values (a.id, pos, 'listed', h.address, h.suburb, h.price, h.listed_on, m, h.bedrooms, h.bathrooms, h.living_areas, h.floor_m2, h.land_m2, h.cv,
        h.agency, h.ad_text, case h.source when 'relab' then 'relab' when 'reinz' then 'reinz' when 'tim' then 'tim' else 'other' end, h.source_url, h.gathered_at, h.id)
      returning id into cid;
    if h.status = 'offered' then update public.for_sale_homes set status = 'for_sale', offered_for = null where id = h.id; end if;
    ph := public.for_sale_photos(h.id);
    select media || coalesce(jsonb_agg(jsonb_build_object('comp', cid, 'from', x #>> '{}') order by o), '[]'::jsonb) into media from jsonb_array_elements(ph) with ordinality as e(x, o);
    out_ := out_ || jsonb_build_object('id', cid, 'for_sale_id', h.id, 'address', h.address, 'photos', jsonb_array_length(ph));
  end loop;
  return jsonb_build_object('appraisal_id', a.id, 'comps', out_, 'media', media, 'skipped', skipped);
end $$;

-- Tim's corrections and private note, and his answers to "Still for sale?": still (checked today), withdrawn, back (on the market again)
create function public.agent_for_sale_save(p_id uuid, p_fields jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare h public.for_sale_homes; f jsonb := case when jsonb_typeof(p_fields) = 'object' then p_fields else '{}'::jsonb end; fs jsonb; k text; at_ timestamptz := now();
  ans text; v jsonb; prob text; td date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into h from public.for_sale_homes where id = p_id for update;
  if not found then raise exception 'That home isn''t on the list'; end if;
  if exists (select 1 from jsonb_object_keys(f) x where x not in ('method', 'price', 'listed_on', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv',
      'agency', 'ad_text', 'listing_id', 'source_url', 'note', 'answer')) then raise exception 'That can''t be changed here'; end if;
  fs := h.field_sources;
  for k, v in select e.key, e.value from jsonb_each(f) e where e.key not in ('note', 'answer') loop
    case k
      when 'method' then h.method := coalesce(public.appraisal_pack_text(v, 100), '');
        prob := public.appraisal_wording_problem(to_jsonb(h.method)); if prob <> '' then raise exception '%', prob; end if;
      when 'price' then h.price := public.appraisal_pack_num(v, 1, 999999999, 'The price')::integer;
      when 'listed_on' then h.listed_on := public.appraisal_pack_date(v, 'The date listed');
        if h.listed_on > td then raise exception 'The date listed can''t be in the future'; end if;
      when 'bedrooms' then h.bedrooms := public.appraisal_pack_num(v, 0, 50, 'Bedrooms')::integer;
      when 'bathrooms' then h.bathrooms := round(public.appraisal_pack_num(v, 0, 50, 'Bathrooms'), 1);
      when 'living_areas' then h.living_areas := public.appraisal_pack_num(v, 0, 9, 'Living areas')::smallint;
      when 'floor_m2' then h.floor_m2 := round(public.appraisal_pack_num(v, 0.1, 99999, 'The floor area'), 1);
      when 'land_m2' then h.land_m2 := round(public.appraisal_pack_num(v, 0.1, 99999999, 'The land area'), 1);
      when 'cv' then h.cv := public.appraisal_pack_num(v, 1, 999999999, 'The capital value')::integer;
      when 'agency' then h.agency := coalesce(public.appraisal_pack_text(v, 150), '');
      when 'ad_text' then h.ad_text := coalesce(public.appraisal_pack_text(v, 8000), '');
      when 'listing_id' then h.listing_id := public.appraisal_pack_text(v, 200);
        if h.listing_id is not null and exists (select 1 from public.for_sale_homes x where x.listing_id = h.listing_id and x.id <> h.id) then raise exception 'Another home on the list has that listing number'; end if;
      when 'source_url' then h.source_url := public.appraisal_pack_url(v);
    end case;
    fs := fs || jsonb_build_object(k, jsonb_build_object('source', 'tim', 'at', at_, 'corrected', true));
  end loop;
  if f ? 'note' then h.note := left(coalesce(public.appraisal_pack_text(f->'note', 4000), ''), 4000); end if;
  ans := lower(coalesce(f->>'answer', ''));
  if ans = 'still' then
    if h.status <> 'for_sale' then raise exception 'Only a home for sale can be checked'; end if;
    h.checked_on := td;
  elsif ans = 'withdrawn' then
    if h.status not in ('for_sale', 'offered') then raise exception 'Only a home for sale can be marked withdrawn'; end if;
    h.status := 'withdrawn'; h.offered_for := null;
  elsif ans = 'back' then
    if h.status <> 'withdrawn' then raise exception 'Only a withdrawn home can come back on the market'; end if;
    if h.addr_key is not null and exists (select 1 from public.for_sale_homes x where x.addr_key = h.addr_key and x.status in ('offered', 'for_sale') and x.id <> h.id) then
      raise exception 'This home is already on the list again';
    end if;
    h.status := 'for_sale'; h.checked_on := td;
  elsif ans <> '' then raise exception 'Answer still, withdrawn or back';
  end if;
  update public.for_sale_homes set method = h.method, price = h.price, listed_on = h.listed_on, bedrooms = h.bedrooms, bathrooms = h.bathrooms, living_areas = h.living_areas,
      floor_m2 = h.floor_m2, land_m2 = h.land_m2, cv = h.cv, agency = h.agency, ad_text = h.ad_text, listing_id = h.listing_id, source_url = h.source_url, note = h.note,
      status = h.status, offered_for = h.offered_for, checked_on = h.checked_on, field_sources = fs
    where id = h.id returning * into h;
  return public.for_sale_json(h);
end $$;

-- a comparables pack's homes for sale, read for an appraisal (Relab, as Tim picks them): each filed as offered for that appraisal, or
-- an open row with the same address or listing number has its fields updated (never one Tim corrected) and is reported as known
create function public.agent_for_sale_offer(p_appraisal uuid, p_pack jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; c jsonb; i int := 0; d_src text; d_at timestamptz; src text; addr text; st text; x record; h public.for_sale_homes; hit boolean; k text; lid text;
  added int := 0; not_listed int := 0; known jsonb := '[]'::jsonb; skipped jsonb := '[]'::jsonb; ids jsonb := '[]'::jsonb; inc jsonb; fs jsonb; ch text[]; f text; nid uuid; mth text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if p_pack is null or jsonb_typeof(p_pack) <> 'object' or p_pack->>'format' is distinct from 'mre.comps/1' then raise exception 'That isn''t a comparables pack (format mre.comps/1)'; end if;
  if length(p_pack::text) > 1000000 then raise exception 'That pack is too big to bring in at once'; end if;
  if jsonb_typeof(p_pack->'comps') is distinct from 'array' then raise exception 'The pack has no list of homes'; end if;
  if jsonb_array_length(p_pack->'comps') > 60 then raise exception 'At most 60 homes in one pack'; end if;
  d_src := coalesce(lower(public.appraisal_pack_text(p_pack->'source', 20)), 'relab');
  d_at := coalesce(public.appraisal_pack_ts(p_pack->'gathered_at'), now());
  for c in select value from jsonb_array_elements(p_pack->'comps') loop
    i := i + 1;
    begin
      if jsonb_typeof(c) <> 'object' then raise exception 'not a home'; end if;
      st := coalesce(lower(public.appraisal_pack_text(c->'status', 20)), 'sold');
      if st <> 'listed' then not_listed := not_listed + 1; continue; end if;
      addr := regexp_replace(coalesce(public.appraisal_pack_text(c->'address', 400), ''), '\s+', ' ', 'g');
      if length(addr) < 3 then raise exception 'no address'; end if;
      if length(addr) > 300 then raise exception 'the address is too long'; end if;
      src := coalesce(lower(public.appraisal_pack_text(c->'source', 20)), d_src);
      src := case when src in ('relab', 'reinz', 'tim') then src else 'report' end;
      select coalesce(public.appraisal_pack_text(c->'suburb', 100), '') as suburb, public.appraisal_pack_num(c->'price', 1, 999999999, 'price')::integer as price,
        public.appraisal_pack_date(c->'listed_on', 'listed_on') as listed_on, public.appraisal_pack_text(c->'method', 100) as method,
        public.appraisal_pack_num(c->'bedrooms', 0, 50, 'bedrooms')::integer as bedrooms, round(public.appraisal_pack_num(c->'bathrooms', 0, 50, 'bathrooms'), 1) as bathrooms,
        public.appraisal_pack_num(c->'living_areas', 0, 9, 'living_areas')::smallint as living_areas,
        round(public.appraisal_pack_num(c->'floor_m2', 0.1, 99999, 'floor_m2'), 1) as floor_m2, round(public.appraisal_pack_num(c->'land_m2', 0.1, 99999999, 'land_m2'), 1) as land_m2,
        public.appraisal_pack_num(c->'cv', 1, 999999999, 'cv')::integer as cv, public.appraisal_pack_text(c->'agency', 150) as agency, public.appraisal_pack_text(c->'ad_text', 8000) as ad_text,
        public.appraisal_pack_url(c->'url') as url, public.appraisal_pack_text(c->'ref', 200) as ref, public.appraisal_pack_text(c->'listing_id', 200) as listing_id,
        coalesce(public.appraisal_pack_ts(c->'gathered_at'), d_at) as gathered_at
        into x;
      mth := x.method;
      if mth is not null and public.appraisal_wording_problem(to_jsonb(mth)) <> '' then mth := null; end if;
      inc := jsonb_strip_nulls(jsonb_build_object('method', mth, 'price', x.price, 'listed_on', x.listed_on, 'bedrooms', x.bedrooms, 'bathrooms', x.bathrooms,
        'living_areas', x.living_areas, 'floor_m2', x.floor_m2, 'land_m2', x.land_m2, 'cv', x.cv, 'agency', x.agency, 'ad_text', x.ad_text, 'source_url', x.url));
      lid := x.listing_id; k := public.sales_addr_key(addr, x.suburb); hit := false;
      if lid is not null then select * into h from public.for_sale_homes where listing_id = lid for update; hit := found; end if;
      if not hit and k is not null then select * into h from public.for_sale_homes where addr_key = k and status in ('offered', 'for_sale') for update; hit := found; end if;
      if hit and h.status = 'sold' then raise exception 'It is on your For-sale list as sold'; end if;
      if hit and h.status = 'withdrawn' then raise exception 'You marked it withdrawn. Put it back on the market from the For-sale list first'; end if;
      if hit then
        fs := h.field_sources; ch := '{}';
        for f in select q.key from jsonb_each(inc) q loop
          if coalesce(fs->f->>'corrected', '') = 'true' then continue; end if;   -- Tim's correction always stays
          if to_jsonb(h)->f is distinct from inc->f then ch := ch || f; end if;
          fs := fs || jsonb_build_object(f, jsonb_build_object('source', src, 'at', x.gathered_at));
        end loop;
        h := jsonb_populate_record(h, (select coalesce(jsonb_object_agg(q.key, q.value), '{}'::jsonb) from jsonb_each(inc) q where q.key = any (ch)));
        update public.for_sale_homes set method = h.method, price = h.price, listed_on = h.listed_on, bedrooms = h.bedrooms, bathrooms = h.bathrooms, living_areas = h.living_areas,
            floor_m2 = h.floor_m2, land_m2 = h.land_m2, cv = h.cv, agency = h.agency, ad_text = h.ad_text, source_url = h.source_url, field_sources = fs,
            listing_id = coalesce(h.listing_id, case when lid is not null and not exists (select 1 from public.for_sale_homes y where y.listing_id = lid) then lid end),
            offered_for = case when h.status = 'offered' then a.id else null end, gathered_at = greatest(h.gathered_at, x.gathered_at)
          where id = h.id;
        known := known || jsonb_build_object('n', i, 'id', h.id, 'address', h.address, 'status', h.status, 'changed', to_jsonb(ch));
        ids := ids || to_jsonb(h.id);
      else
        select coalesce(jsonb_object_agg(q.key, jsonb_build_object('source', src, 'at', x.gathered_at)), '{}'::jsonb) into fs from jsonb_each(inc) q;
        insert into public.for_sale_homes (address, suburb, listing_id, status, offered_for, method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv,
            agency, ad_text, source, source_ref, source_url, gathered_at, field_sources)
          values (addr, x.suburb, lid, 'offered', a.id, coalesce(mth, ''), x.price, x.listed_on, x.bedrooms, x.bathrooms, x.living_areas, x.floor_m2, x.land_m2, x.cv,
            coalesce(x.agency, ''), coalesce(x.ad_text, ''), src, x.ref, x.url, x.gathered_at, fs)
          returning id into nid;
        added := added + 1; ids := ids || to_jsonb(nid);
      end if;
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'address', addr, 'why', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('added', added, 'known', known, 'not_listed', not_listed, 'skipped', skipped, 'ids', ids);
end $$;

-- Needs you: a home for sale on a draft appraisal that has sold (and Tim hasn't said "Leave it"), with the sale from the library
create function public.agent_for_sale_needs() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('comp_id', c.id, 'appraisal_id', v.id, 'home', v.address, 'address', c.address, 'for_sale_id', h.id,
      'sale_id', s.id, 'sold_on', s.sold_on, 'price', s.price, 'source', s.source, 'from_comps', s.from_comps, 'marked_at', h.sold_marked_at)
      order by h.sold_marked_at desc, v.address collate "C", c.position, c.id), '[]'::jsonb) into res
    from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id join public.for_sale_homes h on h.id = c.for_sale_id
    cross join lateral (select x.id, x.sold_on, x.price, x.source, x.from_comps from public.sales_library_read('tim', array[h.sale_id]) x) s
   where v.status <> 'sent' and c.status = 'listed' and c.sold_seen_at is null and h.status = 'sold' and h.sale_id is not null;
  return res;
end $$;

-- "Show it as a recent sale": the comparable becomes the sale (054's linked-comparable rule takes the library's figures); its place in
-- Tim's order and his wording are kept
create function public.agent_comp_for_sale_swap(p_comp uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; h public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  if exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent') then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if c.status <> 'listed' then raise exception 'It is already shown as a sale'; end if;
  select * into h from public.for_sale_homes where id = c.for_sale_id;
  if not found or h.status <> 'sold' or h.sale_id is null then raise exception 'That home hasn''t been marked sold'; end if;
  if exists (select 1 from public.appraisal_comps x where x.appraisal_id = c.appraisal_id and x.sale_id = h.sale_id) then
    raise exception 'That sale is already a comparable on this appraisal';
  end if;
  update public.appraisal_comps set status = 'sold', sale_id = h.sale_id, days_on_market = null, sold_seen_at = null where id = c.id;
  return (select jsonb_build_object('id', x.id, 'status', x.status, 'sale_id', x.sale_id, 'price', x.price, 'sold_on', x.sold_on, 'position', x.position)
    from public.appraisal_comps x where x.id = c.id);
end $$;

-- "Leave it": the comparable stays as a home for sale, and the line goes
create function public.agent_comp_sold_seen(p_comp uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  if exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent') then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  update public.appraisal_comps set sold_seen_at = now() where id = c.id;
  return jsonb_build_object('id', c.id, 'sold_seen_at', now());
end $$;

revoke all on function public.agent_for_sale_list(jsonb), public.agent_for_sale_near(uuid), public.agent_comp_from_for_sale(uuid, uuid[]), public.agent_for_sale_save(uuid, jsonb),
  public.agent_for_sale_offer(uuid, jsonb), public.agent_for_sale_needs(), public.agent_comp_for_sale_swap(uuid), public.agent_comp_sold_seen(uuid) from public, anon;
grant execute on function public.agent_for_sale_list(jsonb), public.agent_for_sale_near(uuid), public.agent_comp_from_for_sale(uuid, uuid[]), public.agent_for_sale_save(uuid, jsonb),
  public.agent_for_sale_offer(uuid, jsonb), public.agent_for_sale_needs(), public.agent_comp_for_sale_swap(uuid), public.agent_comp_sold_seen(uuid) to authenticated;

-- ═══════════════ "Make an updated version" (066's text, as live, with only for_sale_id and sold_seen_at added to the comparables copied) ═══════════════
create or replace function public.agent_appraisal_new_version(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; chain uuid; newest uuid; nid uuid; ex uuid; c record; cid uuid; cmap jsonb := '[]'::jsonb; media jsonb; assets jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status <> 'sent' then raise exception 'Only a sent appraisal is updated this way. This one can still be changed as it is'; end if;
  chain := public.appraisal_chain_of(r.id);
  perform 1 from public.appraisal_views where id = chain for update;   -- one update at a time per chain
  select appraisal_id into newest from public.appraisal_snapshots where chain_id = chain order by version desc limit 1;
  if newest is distinct from r.id then raise exception 'There is a newer version of this appraisal. Update that one'; end if;
  select v.appraisal_id into ex from public.appraisal_versions v join public.appraisal_views a on a.id = v.appraisal_id
   where v.chain_id = chain and a.status <> 'sent' order by v.made_at desc limit 1;
  if ex is not null then return jsonb_build_object('appraisal_id', ex, 'existing', true, 'comps', '[]'::jsonb, 'media', '[]'::jsonb, 'assets', '[]'::jsonb); end if;
  -- the draft never names the sent version's header or video files: they come back as its own once copied (setup.copyPending lists
  -- what is still to copy, so the portal can finish later, and warns before sending while anything is left)
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, sections, fields, setup, kind, private_notes)
    values (r.property_id, r.title, r.address, r.prepared_for, 'draft',
      (select coalesce(jsonb_agg(s order by i), '[]'::jsonb) from jsonb_array_elements(r.sections) with ordinality as e(s, i)
        where not (s->>'type' = 'intro' or (s->>'type' = 'header' and s->>'src' = 'asset'))),
      r.fields,
      (case when jsonb_typeof(r.setup->'headerOpt') = 'object' then jsonb_set(r.setup, '{headerOpt}', (r.setup->'headerOpt') - 'asset') else r.setup end) - 'intro' - 'copyPending'
        || jsonb_build_object('copyPending', jsonb_build_object(
             'media', '[]'::jsonb,
             'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'role', a.role) order by a.created_at), '[]'::jsonb)
                          from public.appraisal_assets a where a.appraisal_id = r.id
                           and ((a.role = 'header' and r.setup->'headerOpt'->>'asset' = a.id::text) or (a.role = 'intro' and r.setup->'intro'->>'asset' = a.id::text))),
             'intro', r.setup->'intro')),
      r.kind, r.private_notes) returning id into nid;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id) values (nid, r.id, chain);
  for c in select * from public.appraisal_comps where appraisal_id = r.id order by position, created_at, id loop
    insert into public.appraisal_comps (appraisal_id, position, shown, status, address, suburb, price, sold_on, listed_on, method, days_to_sell, days_on_market, bedrooms, bathrooms, living_areas,
        floor_m2, land_m2, cv, agency, sold_by_tim, ad_text, compare_text, compare_ticked, compare_step, compare_lifted, compare_held, for_sale_id, sold_seen_at, private_note, ring, distance_m, source, source_ref, source_url, gathered_at, photo_hints)
      values (nid, c.position, c.shown, c.status, c.address, c.suburb, c.price, c.sold_on, c.listed_on, c.method, c.days_to_sell, c.days_on_market, c.bedrooms, c.bathrooms, c.living_areas,
        c.floor_m2, c.land_m2, c.cv, c.agency, c.sold_by_tim, c.ad_text, c.compare_text, c.compare_ticked, c.compare_step, c.compare_lifted, c.compare_held, c.for_sale_id, c.sold_seen_at, c.private_note, c.ring, c.distance_m, c.source, c.source_ref, c.source_url, c.gathered_at, c.photo_hints)
      returning id into cid;
    cmap := cmap || jsonb_build_object('from', c.id, 'to', cid);
  end loop;
  -- the photos still to copy, each with the comparable it now belongs to on the draft
  select coalesce(jsonb_agg(jsonb_build_object('from', m.path, 'comp', (select x->>'to' from jsonb_array_elements(cmap) x where x->>'from' = m.comp_id::text)) order by m.position, m.created_at), '[]'::jsonb)
    into media from public.appraisal_media m where m.appraisal_id = r.id and m.comp_id is not null;
  update public.appraisal_views set setup = jsonb_set(setup, '{copyPending,media}', media) where id = nid;
  select setup->'copyPending'->'assets' into assets from public.appraisal_views where id = nid;
  return jsonb_build_object('appraisal_id', nid, 'existing', false, 'comps', cmap, 'media', media, 'assets', assets);
end $$;
revoke all on function public.agent_appraisal_new_version(uuid) from public, anon;
grant execute on function public.agent_appraisal_new_version(uuid) to authenticated;
