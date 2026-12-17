-- 067: the For-sale list (job b2, Tim, 17 December 2026: all six "yes", and "i won't be approaching relab"). One list of every home
-- for sale Tim has put on an appraisal, offered first next time he appraises nearby; marked sold when the Saturday REINZ update files
-- its sale; "Still for sale?" after 12 weeks rather than dropped. Homes come in only as Tim picks them for an appraisal (the addresses
-- he types, their details loaded by Claude from Relab; or a pack), never a sweep of every listing. homes.co.nz is only ever a
-- button Tim opens himself: nothing here reads it or any listing site.
--
-- Additive only. One new table, two new nullable columns on appraisal_comps, six new triggers (and the table's touch trigger), new functions, and
-- agent_appraisal_new_version replaced with only the two new columns added to the comparables it copies. No existing row is written or
-- changed by applying it (no backfill: a home for sale already on an appraisal joins the list the next time its comparable is saved,
-- or when an updated version is made), no existing policy or grant changes, and nothing about signed records (signatures, fingerprints,
-- guard_signed_agreement) is touched. No sealed copy changes and appraisal_snapshot_build is not changed.
-- Revised 17 December 2026 after an independent review (not yet applied anywhere): offered homes never marked sold; one rule for a
-- home's sale, run from both sides; a wrong match undone; address corrections; Tim's typed figures kept; draft or ready only; paged.
-- Revised again the same day after a second review: matching reads Tim's Sales library corrections (and a correction re-runs it); a
-- sold home whose own details change is checked again; releases before matches; the list's own "withdrawn" marked as such; a pack's
-- unreadable home said plainly.
-- Revised a third time the same day after a third review: a home that lets go of a sale through its own change (Back on the market, or
-- Tim correcting its address, listing number or listing date) frees it for the other homes at once (for_sale_homes_released); the
-- list's own "withdrawn" records why (the sale removed, or no longer fitting); a race in the market-side recheck skips that home.
-- Changed the same day for Tim's ask at 5:00pm ("i would like to be able to type in addresses and have all the details loaded into the
-- report. the point is reduce time spent producing a CMA"): addresses typed on the panel (agent_for_sale_request) wait for Claude
-- (fill_asked_at), whose run (onboarding/FOR-SALE-LOAD-RUN.md) reads them (agent_for_sale_waiting) and fills them from Relab (REINZ
-- once it has been checked as a source) (agent_for_sale_fill), or marks one not found; the pack stays, under a fold. And the fourth review's note: the comments on the
-- market-side recheck's skip now say how long a skipped home stays as it was.
-- Revised again the same day after a fifth review: typing addresses only on a draft or ready appraisal ("Make an updated version to
-- add homes"); a fill with nothing in it refused ("Nothing was read for it: mark it not found instead"), and one with a listing date in
-- the future; the source a home was loaded from, or looked for on, recorded and drawn (fill_source), so the panel names only the
-- source used (Relab; REINZ waits for its own check); "Remove" on a typed address still waiting or not found (agent_for_sale_remove);
-- an address typed again that is already offered with its figures reported as already there, never put back to waiting.
-- Revised again the same day after a sixth review: a fill needs at least one number or date (words, a link or a listing number alone
-- are not a reading), and a listing date over 12 months ago is refused (an old listing never filed as current); an address typed again
-- that is offered with no figure at all is asked for again; "Remove" only on a draft or ready appraisal, in the same words as typing.
-- Revised again the same day after a seventh review: "Remove" refused on an appraisal no longer being prepared says "Make an updated
-- version to change its homes" (typing keeps "to add homes").
--
--   for_sale_homes          one row per home on the market: address and suburb (addr_key worked out by 054's sales_addr_key, as a sale's),
--                           listing_id (REINZ's listing number, unique when given), status offered | for_sale | sold | withdrawn, offered_for
--                           (the appraisal it was read for, only while offered: not yet picked by Tim), offered_for_more (other appraisals a
--                           pack later found it for while still offered: it shows on each of their panels too), the listing's figures
--                           (method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency, ad_text), source
--                           relab | reinz | report | tim | comp, source_ref, source_url, gathered_at, photos (paths of photos already filed
--                           in appraisal_media that it can be copied from: never a second copy of a file), field_sources ({ field: { source,
--                           at, corrected } }: corrected marks Tim's corrections, which an import never overwrites; sold: { source tim, at,
--                           unmarked } when Tim said a sale wasn't this home's; withdrawn: { source tim | auto, at, why }, auto when the list
--                           itself kept an older listing as withdrawn, why sale_removed | no_longer_fits; Tim's removed when he removed a
--                           typed address from a panel, agent_for_sale_remove), note (Tim's private note), sale_id (market_sales, set when
--                           marked sold, on delete set null), sold_marked_at, not_sale_ids (sales Tim said aren't this home's: never used to
--                           mark it sold again), checked_on (the day Tim last said "Still for sale"), fill_asked_at (an address Tim typed,
--                           waiting for Claude to load its details: only while offered; cleared when they arrive, when Claude marks it not
--                           found, field_sources.fill { source, at, not_found, why } (not_found false when loaded: where from), or when Tim
--                           ticks or types it), created_at, updated_at. At most one
--                           open row (offered or for_sale) per addr_key. RLS on: Tim (is_agent) reads; nobody writes directly; anon nothing.
--                           It is NOT market_sales: it never reaches medians, market charts, the past year's sales, the Sales library list
--                           or the DwellHub send, which all read market_sales only.
--   appraisal_comps.for_sale_id   the list row a home for sale on an appraisal belongs to (on delete set null).
--   appraisal_comps.sold_seen_at  Tim tapped "Leave it" on "has sold" for this comparable.
--   for_sale_sales(ids)    (internal) the sales named as Tim's Sales library corrections leave them (054's sales_library_read rule): the
--                           corrected address, suburb, their addr_key, sold_on and listing_id. Matching never reads REINZ's raw values.
--   THE RULE for a home's sale (for_sale_sale_fits, one function used by both sides): the sale (as corrected) has the row's listing
--                           number or the same addr_key, it sold on or after the row's listed_on (else the New Zealand date it joined the list), Tim hasn't said
--                           it isn't this home's (not_sale_ids), and no other row is marked sold with it. for_sale_sold_match picks the
--                           newest such sale: candidates under the row's address or listing number as filed, and (for a write to the row)
--                           sales corrected to them, or (from the market side) the sale being checked. Only a row with status for_sale is
--                           ever matched: an offered row (a pack's, not yet ticked by Tim) never is.
--   for_sale_homes_rules (before insert or update on for_sale_homes; by name before for_sale_homes_touch): on every write, a row for_sale
--                           whose sale is already in market_sales becomes sold (so a home joining the list, an offered home Tim ticks, a
--                           corrected address, date or listing number, and "back on the market" all find a sale already filed); a sold row
--                           whose own address, suburb, listing_id, listed_on or not_sale_ids changes is checked against its sale again and
--                           loses it when it no longer fits; a sold row whose sale_id is cleared (Tim removed the sale: on delete set null;
--                           or the sale no longer fits) goes back to for_sale and is matched afresh, or to withdrawn (field_sources.withdrawn
--                           source auto, why sale_removed when the sale is gone from market_sales, else no_longer_fits) when the home is on the
--                           list again under a newer listing (one open row per address), so removing a sale is never refused because of this
--                           list. offered_for,
--                           offered_for_more and fill_asked_at are kept only while offered, sale_id and sold_marked_at only while sold.
--   appraisal_comps_b_forsale (before insert or update on appraisal_comps; by name after 054's appraisal_comps_a_library and before 034's
--                           appraisal_comps_guard): a comparable with status listed and no for_sale_id is filed: linked to the open row with
--                           the same addr_key (an offered row becomes for_sale; the row's blanks are filled from the comparable), else a new
--                           for_sale row from its figures (source from the comparable, else comp). Figures from a comparable Tim typed
--                           (source tim) are marked as his corrections. A linked listed comparable whose figures Tim changes (method, price,
--                           listed_on, bedrooms, bathrooms, living areas, floor and land area, cv, agency, ad_text) gives the list row the
--                           new values as his corrections; a changed address or suburb goes to the row too, unless another open row has that
--                           address (the row is then left, and the comparable still saves). A double tap filing the same home twice links
--                           the second to the first. Sold and context comparables are untouched. On a sent appraisal it does nothing (034's
--                           guard then refuses the write, so nothing is left half done).
--   appraisal_media_for_sale (after insert on appraisal_media): a photo filed on a listed comparable that has a list row is recorded on that
--                           row (its path; one per file name, so a copy made for another appraisal is not recorded twice).
--   for_sale_sales_recheck(ids) (internal) the market side of THE RULE for the sales named, each as corrected: first a row a sale marked
--                           sold that it no longer fits loses it (for_sale_homes_rules then puts it back on the market), then each row
--                           for_sale with its listing number or address takes its newest fitting sale. Sold rows first, so a sale moving
--                           from one home to another reaches the second whatever the ids. A home whose write meets a unique_violation (only
--                           possible when two saves land at the same moment) is skipped and left as it was, never the database's message to
--                           Tim: a sold home skipped this way keeps its sale until its address, suburb, listing number, listing date or
--                           not-this-home's sales change, or the sale is filed again; a home for sale skipped this way is matched at its next
--                           write, or when the sale is filed again.
--   for_sale_homes_released (after update on for_sale_homes, when old.sale_id is set and sale_id changes; a plain after update, since the
--                           rules trigger clears sale_id without it in the SET list): the recheck for the sale the row let go of, so Back on
--                           the market, or Tim correcting the home's address, listing number or listing date, gives that sale to another home
--                           for sale with its address or listing number at once (never only at that home's next write).
--   market_sales_for_sale (after insert or update of listing_id, addr_key, sold_on, address, suburb on market_sales): the recheck for the
--                           sale, skipped when no correction applies to it and no home has its address or listing number or is marked with
--                           it. This covers the Saturday REINZ run (agent_sales_import through sales_file) and every other filing.
--   sale_corrections_for_sale (constraint trigger after insert, update or delete on sale_corrections, deferred to the end of the transaction,
--                           so a correction replaced in one save, cleared then added, is read once): the recheck for the sales the old and
--                           new correction apply to (its sale; or, made on the property, every sale of it from that sale on), when the field
--                           is address, suburb, sold_on or listing_id. market_sales and sale_corrections are never changed here;
--                           sales_correct_set, agent_sale_correct and sales_library_read are unchanged.
--   Tim's functions (security definer, is_agent, revoked from public and anon, granted to authenticated). Each catches a unique_violation
--   from a double tap and says it plainly, never the raw duplicate-key message.
--     agent_for_sale_list(filter)      the For-sale list page: status for_sale | to_check | sold | withdrawn | all, a search, page (50 rows a
--                                      page, as agent_sales_library), never an offered row nor one Tim removed from a panel
--                                      (agent_for_sale_remove); counts from the table's own columns; only the page's rows drawn, their
--                                      sales read in one sales_library_read call.
--     agent_for_sale_near(appraisal)   the Add panel: offered for this appraisal (offered_for, or in offered_for_more), then this suburb and
--                                      the suburbs joined with it (suburb_groups mode one_suburb), then the rest of the list's homes for sale;
--                                      never one already on it, and never one a pack offered only for other appraisals. Each row's fill
--                                      (from for_sale_json) says waiting or not_found (with fill_why) for an address Tim typed in, and
--                                      fill_source the source it was loaded from or looked for on (relab | reinz).
--     agent_comp_from_for_sale(appraisal, ids)  adds listed comparables from list rows (copying their figures, linked), refused on a sent
--                                      appraisal; a typed address still waiting for its details is skipped ("Its details are still loading"); returns the new comparables and the photos to copy ({ comp, from }), only one for a listing
--                                      over 12 months old (REINZ licence: all images but one gone 12 months after the listing date): the
--                                      cover when one is, else the first.
--     agent_for_sale_save(id, fields)  Tim's corrections (address and suburb too: refused plainly when another open row has that address)
--                                      and note, and the answers still (checked_on today), withdrawn, back (from withdrawn, or from sold:
--                                      that sale goes into not_sale_ids). Returns the row as stored, so a save that finds its sale says so.
--     agent_for_sale_offer(appraisal, pack)  an mre.comps/1 pack's homes for sale (status listed only) filed as offered for that appraisal,
--                                      or, when a row has the same listing number or an open row the same addr_key, its fields not corrected
--                                      by Tim updated and reported as known (an offered row stays offered for its appraisal and is offered
--                                      for this one too, in offered_for_more). Nothing reaches the appraisal without Tim's tick. A home it
--                                      can't read is reported in plain words (the field's own name), never the database's message.
--     agent_for_sale_request(appraisal, addresses)  "Type in the addresses": up to 20, each with its suburb after the last comma (else
--                                      refused: "Add the suburb, e.g. 14 Sample Street, Saint Clair"; 3 to 300 characters), filed as offered
--                                      for the appraisal and waiting (fill_asked_at); one already for sale is not added again (already, with
--                                      on_this when it is on this appraisal); one only offered with its figures (at least one of price,
--                                      listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv) is offered here too and reported
--                                      in already (offered true), never put back to waiting; one only offered and still waiting, not found,
--                                      or with no figure at all is asked again and offered here too. Refused unless the appraisal is a draft or ready
--                                      ("This appraisal isn't being prepared any more. Make an updated version to add homes"). Returns
--                                      { asked, already, refused }, each reason in plain words.
--     agent_for_sale_waiting()         for Claude's run: every typed address still waiting, on a draft or ready appraisal, oldest first
--                                      ({ id, address, suburb, appraisal_id }).
--     agent_for_sale_fill(id, fields, source)  for Claude's run: one waiting address's figures (method, price, listed_on, bedrooms, bathrooms,
--                                      living_areas, floor_m2, land_m2, cv, agency, ad_text, listing_id, source_url) from relab (reinz kept
--                                      for when REINZ has been checked), each marked with that source, fill_asked_at cleared, the source
--                                      recorded (field_sources.fill); never a field Tim corrected (kept); a listing number another row has
--                                      is left off; nothing read refused ("Nothing was read for it: mark it not found instead": at least
--                                      one number or date is needed, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2
--                                      or cv; agency, method, ad text, a link or a listing number alone are not a reading); a listing date
--                                      in the future refused ("The date listed can't be in the future"), and one over 12 months ago ("The
--                                      date listed is over 12 months ago, so it isn't a current listing: mark it not found instead"); or
--                                      { not_found, why }: shown as "Not found: why" for a not-found reason, "Couldn't load: why" for any
--                                      other (no why: "Not found on Relab"). The same checks and plain words as
--                                      agent_for_sale_offer. The row stays offered until Tim ticks it.
--     agent_for_sale_remove(appraisal, id)  "Remove" on the panel, on a typed address still waiting or not found: taken off this
--                                      appraisal's panel only when it is offered for another too; else withdrawn (field_sources.withdrawn
--                                      { source tim, at, why removed }), any listing number let go, and never on the list page. Refused
--                                      unless the appraisal is a draft or ready (the same words as agent_for_sale_request; the panel shows
--                                      no Remove then), and on a row not offered for this appraisal, one already ticked, and one with its
--                                      figures.
--     agent_for_sale_needs()           Needs you: on appraisals with status draft or ready (never presented, archived or sent), each listed
--                                      comparable whose list row has sold, until "Leave it" or the swap, with the sale's date and price, all
--                                      sales read in one sales_library_read call.
--     agent_comp_for_sale_swap(comp)   "Show it as a recent sale": status sold, linked to the sale (sale_id); position and Tim's wording kept;
--                                      054's linked-comparable rule then takes the figures from the library. Draft or ready only.
--     agent_comp_sold_seen(comp)       "Leave it". Draft or ready only.
--   Internal (nobody may call): for_sale_src, for_sale_photos, for_sale_sales, for_sale_sale_fits, for_sale_sold_match, for_sale_json,
--                           for_sale_rows_json, for_sale_homes_rules, appraisal_comp_for_sale, appraisal_media_for_sale, for_sale_sales_recheck,
--                           market_sales_for_sale, sale_corrections_for_sale, for_sale_homes_released.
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
--   sales_correct_set and agent_sale_correct (054), sales_library_read (054), sales_sync_comps, market_sales_keep  unchanged; the new
--                               trigger on sale_corrections reads what they write.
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
  offered_for_more uuid[] not null default '{}' check (cardinality(offered_for_more) <= 50),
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
  not_sale_ids uuid[] not null default '{}' check (cardinality(not_sale_ids) <= 50),
  checked_on date,
  fill_asked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint for_sale_homes_offered_check check ((offered_for is null and cardinality(offered_for_more) = 0) or status = 'offered')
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
-- another comparable linked to the row), in the order recorded; once the listing is over 12 months old only one (REINZ licence): the
-- cover photo when one of them is a cover, else the first
create function public.for_sale_photos(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  with h as (select * from public.for_sale_homes where id = p_id),
  p as (select e.v #>> '{}' path, e.o from h, jsonb_array_elements(h.photos) with ordinality as e(v, o) where jsonb_typeof(e.v) = 'string'),
  r as (select p.o, coalesce((select m.path from public.appraisal_media m where m.path = p.path),
      (select m.path from public.appraisal_media m join public.appraisal_comps c on c.id = m.comp_id
        where c.for_sale_id = p_id and m.path like '%/' || replace(replace(regexp_replace(p.path, '^.*/', ''), '%', '\%'), '_', '\_') order by m.created_at, m.id limit 1)) path from p),
  ok as (select r.path, r.o, row_number() over (order by coalesce((select bool_or(m.cover) from public.appraisal_media m where m.path = r.path), false) desc, r.o) n
           from r where r.path is not null)
  select coalesce(jsonb_agg(ok.path order by ok.o), '[]'::jsonb) from ok, h
   where ok.n = 1 or coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= ((now() at time zone 'Pacific/Auckland')::date - interval '12 months')::date
$$;

-- (internal) the sales named, as Tim's Sales library corrections leave them (the same rule as sales_library_read, 054: a fact about the
-- sale is its own correction; a fact about the home, the newest correction made on this sale or an earlier one of the property): the
-- address, suburb, address key (sales_addr_key of the corrected address and suburb), date sold and listing number. Only the sales
-- named are read, and only the four fields matching needs, so the Saturday run reads one sale at a time cheaply.
create function public.for_sale_sales(p_ids uuid[])
returns table (id uuid, address text, suburb text, addr_key text, sold_on date, listing_id text)
language plpgsql stable security definer set search_path = public as $$
begin
  -- plpgsql (not sql) so its plan is kept between calls: the Saturday run calls it once for each sale filed. Tim's corrections read once
  -- per sale (one lateral); the address key worked out again only when he corrected the address or suburb (else the stored one, the
  -- same by definition)
  return query
  select w.id, w.a_address, w.a_suburb, case when w.moved then public.sales_addr_key(w.a_address, w.a_suburb) else w.addr_key end, w.a_sold_on, w.a_listing
    from (select ms.id, ms.addr_key, c.ov ? 'address' or c.ov ? 'suburb' moved,
        case when c.ov ? 'address' then coalesce(c.ov->>'address', '') else ms.address end a_address,
        case when c.ov ? 'suburb' then coalesce(c.ov->>'suburb', ms.suburb) else ms.suburb end a_suburb,
        case when c.ov ? 'sold_on' then coalesce((c.ov->>'sold_on')::date, ms.sold_on) else ms.sold_on end a_sold_on,
        case when c.ov ? 'listing_id' then c.ov->>'listing_id' else ms.listing_id end a_listing
      from public.market_sales ms
      cross join lateral (select coalesce(jsonb_object_agg(x.field, x.value), '{}'::jsonb) ov from (select distinct on (sc.field) sc.field, sc.value from public.sale_corrections sc
          where sc.cleared_at is null and sc.field in ('address', 'suburb', 'sold_on', 'listing_id')
            and (sc.sale_id = ms.id or (sc.sale_id is null and sc.prop_key = coalesce(ms.addr_key, 'sale:' || ms.id::text) and sc.sold_on <= ms.sold_on))
          order by sc.field, (sc.sale_id is null), sc.sold_on desc, sc.set_at desc, sc.id) x) c
     where ms.id = any (p_ids)) w;
end $$;

-- (internal) THE rule for a home's sale, used everywhere (for_sale_sold_match, for_sale_homes_rules, for_sale_sales_recheck): the sale
-- (as Tim's corrections leave it: for_sale_sales) has the row's listing number or the same address (addr_key, worked out from the
-- row's own address and suburb, so it holds in a before trigger too), it sold on or after the row's listing date (else the day it
-- joined the list, in New Zealand), Tim hasn't said it isn't this home's sale (not_sale_ids), and no other row on the list is marked
-- sold with it
create function public.for_sale_sale_fits(h public.for_sale_homes, p_sale uuid, p_key text, p_listing text, p_sold date) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  -- plpgsql (not sql) so its plan is kept between calls
  return coalesce((p_listing is not null and p_listing = h.listing_id) or (p_key is not null and p_key = public.sales_addr_key(h.address, h.suburb)), false)
     and coalesce(p_sold >= coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date), false)
     and not coalesce(p_sale = any (h.not_sale_ids), false)
     and not exists (select 1 from public.for_sale_homes o where o.sale_id = p_sale and o.id <> h.id);
end $$;   -- always true or false, never null (a null would read as "still fits")

-- (internal) the newest sale in market_sales that fits the row (for_sale_sale_fits, on the sales as Tim's corrections leave them), or
-- null. Candidates: the sales with its address or listing number as REINZ filed them (by the two indexes, market_sales_key_idx and
-- market_sales_listing_idx); then, called with no p_sale (a write to the home itself: for_sale_homes_rules), also a sale Tim corrected
-- to its listing number and the sales of each property whose address or suburb he corrected (his own corrections, so few); called with
-- p_sale (the market side, for_sale_sales_recheck: that sale was filed or corrected), that sale instead, since every other corrected
-- sale was matched when its correction was made or when the home last changed. Each candidate is read as corrected and kept only when
-- its corrected address or listing number is the home's, before the full rule is checked, so a sale corrected away is never taken.
create function public.for_sale_sold_match(h public.for_sale_homes, p_sale uuid default null) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare k text := public.sales_addr_key(h.address, h.suburb); ids uuid[]; sid uuid;
begin
  if k is null and h.listing_id is null then return null; end if;
  select array_agg(distinct q.id) into ids from (
      select s.id from public.market_sales s where k is not null and s.addr_key = k
      union all select s.id from public.market_sales s where h.listing_id is not null and s.listing_id = h.listing_id
      union all select p_sale where p_sale is not null
      union all select c.sale_id from public.sale_corrections c
        where p_sale is null and h.listing_id is not null and c.cleared_at is null and c.field = 'listing_id' and c.sale_id is not null and c.value #>> '{}' = h.listing_id
      union all select s.id from public.sale_corrections c join public.market_sales s on s.addr_key = c.prop_key and s.sold_on >= c.sold_on
        where p_sale is null and k is not null and c.cleared_at is null and c.sale_id is null and c.field in ('address', 'suburb')
      union all select s.id from public.sale_corrections c join public.market_sales s on s.id = case when c.prop_key ~ '^sale:[0-9a-f-]{36}$' then substr(c.prop_key, 6)::uuid end
        where p_sale is null and k is not null and c.cleared_at is null and c.sale_id is null and c.field in ('address', 'suburb')) q
   where q.id is not null;
  if ids is null then return null; end if;
  select x.id into sid
    from (select y.* from public.for_sale_sales(ids) y where (k is not null and y.addr_key = k) or (h.listing_id is not null and y.listing_id = h.listing_id) offset 0) x
    join public.market_sales s on s.id = x.id
   where public.for_sale_sale_fits(h, x.id, x.addr_key, x.listing_id, x.sold_on)
   order by x.sold_on desc, s.created_at desc, x.id desc limit 1;
  return sid;
end $$;

-- (internal) one row as Tim's screens draw it: days on the market, how many appraisals it is on, Still for sale? (ask), the sale when
-- sold (p_sale: read by the caller, many rows' sales in one sales_library_read call)
create function public.for_sale_json(h public.for_sale_homes, p_sale jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; sale jsonb := case when h.sale_id is not null and jsonb_typeof(p_sale) = 'object' then p_sale end; days int;
begin
  days := case when h.listed_on is null then null when h.status = 'sold' then case when sale is not null then greatest(0, (sale->>'sold_on')::date - h.listed_on) end
    when h.status in ('offered', 'for_sale') then greatest(0, td - h.listed_on) end;
  return jsonb_build_object('id', h.id, 'address', h.address, 'suburb', h.suburb, 'status', h.status, 'listing_id', h.listing_id, 'offered_for', h.offered_for,
    'method', h.method, 'price', h.price, 'listed_on', h.listed_on, 'bedrooms', h.bedrooms, 'bathrooms', h.bathrooms, 'living_areas', h.living_areas,
    'floor_m2', h.floor_m2, 'land_m2', h.land_m2, 'cv', h.cv, 'agency', h.agency, 'ad_text', h.ad_text, 'source', h.source, 'source_url', h.source_url,
    'gathered_at', h.gathered_at, 'note', h.note, 'checked_on', h.checked_on, 'created_at', h.created_at, 'sold_marked_at', h.sold_marked_at,
    'corrected', (select coalesce(jsonb_agg(k order by k), '[]'::jsonb) from jsonb_each(h.field_sources) f(k, v) where f.v->>'corrected' = 'true'),
    'days', days, 'new', h.status = 'offered',
    -- withdrawn by Tim ('tim'), or by the list itself when its sale was let go and the home is on the list again under a newer listing
    -- ('auto'), with why (withdrawn_why: sale_removed, Tim removed the sale; no_longer_fits, the sale no longer fits this listing), and
    -- whether that newer listing is still open (newer_open: Back on the market can't be used on the older one while it is)
    'withdrawn_by', case when h.status = 'withdrawn' then coalesce(h.field_sources->'withdrawn'->>'source', 'tim') end,
    'withdrawn_why', case when h.status = 'withdrawn' and h.field_sources->'withdrawn'->>'source' = 'auto' then coalesce(h.field_sources->'withdrawn'->>'why', 'sale_removed') end,
    'newer_open', h.status = 'withdrawn' and exists (select 1 from public.for_sale_homes x where x.id <> h.id and x.status in ('offered', 'for_sale') and x.addr_key = h.addr_key),
    'ask', h.status = 'for_sale' and td - greatest(h.listed_on, h.checked_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= 84,
    -- an address Tim typed in (agent_for_sale_request), while offered: waiting for Claude to load its details, or not found (with
    -- Claude's plain reason, naming the source it looked on), else null
    'fill', case when h.status <> 'offered' then null when h.fill_asked_at is not null then 'waiting'
      when h.field_sources->'fill'->>'not_found' = 'true' then 'not_found' end,
    'fill_why', case when h.status = 'offered' and h.fill_asked_at is null and h.field_sources->'fill'->>'not_found' = 'true' then h.field_sources->'fill'->>'why' end,
    -- where Claude's run loaded it from, or looked for it (relab | reinz), while offered and no longer waiting: the panel names that
    -- source only ("Loaded from Relab"), never one not used
    'fill_source', case when h.status = 'offered' and h.fill_asked_at is null then h.field_sources->'fill'->>'source' end,
    'appraisals', (select count(distinct c.appraisal_id) from public.appraisal_comps c where c.for_sale_id = h.id),
    'photos_n', jsonb_array_length(public.for_sale_photos(h.id)), 'sale', sale);
end $$;

-- (internal) the rows named, in that order, as Tim's screens draw them: every sale they were marked with read in ONE
-- sales_library_read('tim', ids) call (it works out each property file's key once per call), and none when no row has a sale
create function public.for_sale_rows_json(p_ids uuid[]) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sids uuid[]; sales jsonb := '{}'::jsonb;
begin
  if p_ids is null or cardinality(p_ids) = 0 then return '[]'::jsonb; end if;
  select array_agg(distinct h.sale_id) into sids from public.for_sale_homes h where h.id = any (p_ids) and h.sale_id is not null;
  if sids is not null then
    select coalesce(jsonb_object_agg(x.id::text, jsonb_build_object('id', x.id, 'sold_on', x.sold_on, 'price', x.price, 'address', x.address, 'suburb', x.suburb,
        'source', x.source, 'from_comps', x.from_comps)), '{}'::jsonb) into sales
      from public.sales_library_read('tim', sids) x;
  end if;
  return (select coalesce(jsonb_agg(public.for_sale_json(h, sales->(h.sale_id::text)) order by u.o), '[]'::jsonb)
    from unnest(p_ids) with ordinality as u(id, o) join public.for_sale_homes h on h.id = u.id);
end $$;

-- ═══════════════ every write to a row keeps its rules (before insert or update on for_sale_homes) ═══════════════
create function public.for_sale_homes_rules() returns trigger
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  -- a sold home whose own details changed (its address, suburb, listing number, listing date, or the sales Tim said aren't its own: on
  -- the list page, or through a comparable) is checked against its sale again (as Tim's corrections leave the sale): one that no longer
  -- fits is cleared, and the home goes back on the market below
  if tg_op = 'UPDATE' and old.status = 'sold' and new.status = 'sold' and new.sale_id is not null and new.sale_id is not distinct from old.sale_id
     and (new.address, new.suburb, new.listing_id, new.listed_on, new.not_sale_ids) is distinct from (old.address, old.suburb, old.listing_id, old.listed_on, old.not_sale_ids)
     and not exists (select 1 from public.for_sale_sales(array[new.sale_id]) x where public.for_sale_sale_fits(new, x.id, x.addr_key, x.listing_id, x.sold_on)) then
    new.sale_id := null;
  end if;
  -- the sale it was marked with is gone (Tim removed it from the Sales library: market_sales' on delete set null, or the sale no longer
  -- fits): on the market again and matched afresh; kept as withdrawn instead when the home is on the list again under a newer listing
  -- (one open row per address), so removing a sale is never refused because of this list. Withdrawn this way is recorded as the list's
  -- own doing (field_sources.withdrawn source auto), so the page never says Tim marked it, with why: sale_removed when the sale is no
  -- longer in market_sales (Tim removed it: on delete set null runs after the sale is gone), else no_longer_fits (the home's own details,
  -- or the sale's, changed so it no longer fits)
  if tg_op = 'UPDATE' and old.status = 'sold' and new.status = 'sold' and old.sale_id is not null and new.sale_id is null then
    new.status := case when exists (select 1 from public.for_sale_homes x where x.id <> new.id and x.status in ('offered', 'for_sale')
      and x.addr_key = public.sales_addr_key(new.address, new.suburb)) then 'withdrawn' else 'for_sale' end;
    if new.status = 'withdrawn' then new.field_sources := new.field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'auto', 'at', now(),
      'why', case when exists (select 1 from public.market_sales s where s.id = old.sale_id) then 'no_longer_fits' else 'sale_removed' end)); end if;
  end if;
  -- offered_for, offered_for_more and fill_asked_at (waiting for Claude to load its details) only while offered (not yet Tim's); a
  -- sale only while sold
  if new.status <> 'offered' then new.offered_for := null; new.offered_for_more := '{}'; new.fill_asked_at := null; end if;
  if new.status <> 'sold' then new.sale_id := null; new.sold_marked_at := null; end if;
  -- a home for sale whose sale is already in market_sales is sold, whichever way it got here (a new row, an offered home Tim ticked, a
  -- corrected address, date or listing number, back on the market). A home only offered (Tim hasn't ticked it) is never marked sold.
  if new.status = 'for_sale' then
    sid := public.for_sale_sold_match(new);
    if sid is not null then new.status := 'sold'; new.sale_id := sid; new.sold_marked_at := now(); end if;
  end if;
  return new;
end $$;
-- by name, before for_sale_homes_touch
create trigger for_sale_homes_rules before insert or update on public.for_sale_homes for each row execute function public.for_sale_homes_rules();

-- ═══════════════ filing a home for sale from a comparable (before insert or update on appraisal_comps) ═══════════════
create function public.appraisal_comp_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; f public.for_sale_homes; fid uuid; fs jsonb; at_ timestamptz := now(); pth text; src text; mark jsonb; inc jsonb; upd jsonb := '{}'::jsonb; fld text;
  tim jsonb := jsonb_build_object('source', 'tim', 'at', now(), 'corrected', true);
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it (and so undoes anything done here)
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if new.status <> 'listed' then return new; end if;
  if new.for_sale_id is null then
    -- the comparable's figures, and how each is marked on the list: a comparable Tim typed (source tim) gives his corrections, which a
    -- pack brought in later never overwrites
    src := public.for_sale_src(new.source);
    mark := jsonb_build_object('source', src, 'at', coalesce(new.gathered_at, at_)) || case when src = 'tim' then '{"corrected": true}'::jsonb else '{}'::jsonb end;
    inc := jsonb_strip_nulls(jsonb_build_object('method', nullif(new.method, ''), 'price', new.price, 'listed_on', new.listed_on, 'bedrooms', new.bedrooms,
      'bathrooms', new.bathrooms, 'living_areas', new.living_areas, 'floor_m2', new.floor_m2, 'land_m2', new.land_m2, 'cv', new.cv,
      'agency', nullif(new.agency, ''), 'ad_text', nullif(new.ad_text, '')));
    k := public.sales_addr_key(new.address, new.suburb);
    if k is not null then select * into f from public.for_sale_homes where addr_key = k and status in ('offered', 'for_sale') for update; end if;
    if k is not null and f.id is not null then
      -- the open row with the same address: an offered one becomes Tim's; its blanks are filled from the comparable (each marked as
      -- above), nothing else changes
      select coalesce(jsonb_object_agg(q.key, q.value), '{}'::jsonb) into upd from jsonb_each(inc) q where coalesce(to_jsonb(f)->>q.key, '') = '';
      f := jsonb_populate_record(f, upd);
      update public.for_sale_homes set status = 'for_sale', method = f.method, price = f.price, listed_on = f.listed_on, bedrooms = f.bedrooms, bathrooms = f.bathrooms,
          living_areas = f.living_areas, floor_m2 = f.floor_m2, land_m2 = f.land_m2, cv = f.cv, agency = f.agency, ad_text = f.ad_text,
          source_url = coalesce(f.source_url, new.source_url),
          field_sources = f.field_sources || (select coalesce(jsonb_object_agg(q.key, mark), '{}'::jsonb) from jsonb_each(upd) q)
        where id = f.id;
      fid := f.id;
    else
      select coalesce(jsonb_object_agg(q.key, mark), '{}'::jsonb) into fs from jsonb_each(inc) q;
      begin
        insert into public.for_sale_homes (address, suburb, status, method, price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv, agency, ad_text,
            source, source_ref, source_url, gathered_at, field_sources)
          values (new.address, new.suburb, 'for_sale', new.method, new.price, new.listed_on, new.bedrooms, new.bathrooms, new.living_areas, new.floor_m2, new.land_m2, new.cv,
            new.agency, new.ad_text, src, new.source_ref, new.source_url, new.gathered_at, fs)
          returning id into fid;
      exception when unique_violation then
        -- a second save at the same moment filed the same home first (a double tap): this comparable joins that row
        select id into fid from public.for_sale_homes where addr_key = k and status in ('offered', 'for_sale');
        if fid is null then raise exception 'This home was being added to your For-sale list at the same moment. Save it again'; end if;
        update public.for_sale_homes set status = 'for_sale' where id = fid;
      end;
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
  -- a linked home for sale whose figures Tim changed: the list keeps his correction for next time; a corrected address or suburb goes to
  -- the list too, unless another open row already has that address (the row is then left as it is, and the save goes ahead)
  if tg_op = 'UPDATE' and old.for_sale_id is not distinct from new.for_sale_id and old.status = 'listed' then
    select * into f from public.for_sale_homes where id = new.for_sale_id for update;
    if not found then return new; end if;
    fs := f.field_sources;
    foreach fld in array array['method', 'price', 'listed_on', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'agency', 'ad_text'] loop
      if to_jsonb(new)->fld is distinct from to_jsonb(old)->fld then upd := upd || jsonb_build_object(fld, to_jsonb(new)->fld); fs := fs || jsonb_build_object(fld, tim); end if;
    end loop;
    if new.address is distinct from old.address or new.suburb is distinct from old.suburb then
      k := public.sales_addr_key(new.address, new.suburb);
      if f.status not in ('offered', 'for_sale') or k is null
         or not exists (select 1 from public.for_sale_homes x where x.id <> f.id and x.status in ('offered', 'for_sale') and x.addr_key = k) then
        upd := upd || jsonb_build_object('address', new.address, 'suburb', coalesce(new.suburb, ''));
        if new.address is distinct from old.address then fs := fs || jsonb_build_object('address', tim); end if;
        if new.suburb is distinct from old.suburb then fs := fs || jsonb_build_object('suburb', tim); end if;
      end if;
    end if;
    if upd <> '{}'::jsonb then
      f := jsonb_populate_record(f, upd);
      begin
        -- the list's rules (for_sale_homes_rules) then match it afresh: a corrected address or listing date may find its sale
        update public.for_sale_homes set method = f.method, price = f.price, listed_on = f.listed_on, bedrooms = f.bedrooms, bathrooms = f.bathrooms, living_areas = f.living_areas,
            floor_m2 = f.floor_m2, land_m2 = f.land_m2, cv = f.cv, agency = f.agency, ad_text = f.ad_text, address = f.address, suburb = f.suburb, field_sources = fs
          where id = f.id;
      exception when unique_violation then null;   -- another row took that address at the same moment: the row is left as it was
      end;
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

-- ═══════════════ a sale filed into the library, or corrected there, marks the home sold ═══════════════
-- (internal) the market side of THE rule, for the sales named, each read as Tim's corrections leave it (for_sale_sales): a home this
-- sale marked sold that it no longer fits (its date, address or listing number changed or was corrected) loses it, and
-- for_sale_homes_rules puts it back on the market and matches it afresh; then each home for sale with the sale's listing number or
-- address (never one only offered: Tim hasn't ticked it) takes its newest fitting sale. Releases come first (sold rows before rows for
-- sale), so a sale moving from one home to another always reaches the second, whatever the rows' ids. Each home's write is its own
-- step: one that meets another row's address or listing number (a unique_violation, only possible when two saves land at the same
-- moment) is skipped and left as it was, so a race never ends Tim's save with the database's own message. A sold home skipped this
-- way keeps its sale until its address, suburb, listing number, listing date or not-this-home's sales change (for_sale_homes_rules
-- checks it again only then), or the sale is filed again; a home for sale skipped this way is matched at its next write, or when the
-- sale is filed again.
create function public.for_sale_sales_recheck(p_ids uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare x record; h public.for_sale_homes; hid uuid; sid uuid;
begin
  if p_ids is null or cardinality(p_ids) = 0 then return; end if;
  for x in select * from public.for_sale_sales(p_ids) loop
    for hid in select f.id from public.for_sale_homes f
        where (f.status = 'for_sale' and ((x.listing_id is not null and f.listing_id = x.listing_id) or (x.addr_key is not null and f.addr_key = x.addr_key)))
           or (f.status = 'sold' and f.sale_id = x.id)
        order by (f.status = 'sold') desc, f.id for update loop
      select * into h from public.for_sale_homes where id = hid;   -- as it is now: an earlier step of this loop may have changed it
      begin
        if h.status = 'sold' and h.sale_id = x.id then
          if not public.for_sale_sale_fits(h, x.id, x.addr_key, x.listing_id, x.sold_on) then update public.for_sale_homes set sale_id = null where id = h.id; end if;
        elsif h.status = 'for_sale' then
          sid := public.for_sale_sold_match(h, x.id);
          if sid is not null then update public.for_sale_homes set status = 'sold', sale_id = sid, sold_marked_at = now() where id = h.id; end if;
        end if;
      exception when unique_violation then null;   -- two saves at the same moment: this home is left as it was (see above for how long)
      end;
    end loop;
  end loop;
end $$;

-- ═══════════════ a home that lets go of a sale through its own change frees it for the others (after update on for_sale_homes) ═══════════════
-- Whenever a row's sale_id changes from a sale (Tim taps Back on the market; he corrects its address, listing number or listing date so
-- the sale no longer fits; or the market side releases it), the sale it let go of is matched again from the market side
-- (for_sale_sales_recheck): another home for sale with that sale's address or listing number takes it now, never only at its own next
-- write. A plain after update (not "of sale_id": for_sale_homes_rules clears sale_id without it being in the SET list). A sale Tim removed
-- (on delete set null) is no longer read, so nothing is matched to it.
create function public.for_sale_homes_released() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.for_sale_sales_recheck(array[old.sale_id]);
  return null;
end $$;
create trigger for_sale_homes_released after update on public.for_sale_homes for each row
  when (old.sale_id is not null and new.sale_id is distinct from old.sale_id) execute function public.for_sale_homes_released();

-- after insert or update on market_sales: the sale as filed (the Saturday REINZ run through agent_sales_import and sales_file, and every
-- other filing). market_sales itself is never changed.
create function public.market_sales_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- most sales of a Saturday run are of no home on the list: with no correction of Tim's applying to the sale (so it reads as filed)
  -- and no home for sale with its address or listing number, nor one marked sold with it, there is nothing to do
  if not exists (select 1 from public.sale_corrections sc where sc.cleared_at is null and sc.field in ('address', 'suburb', 'sold_on', 'listing_id')
       and (sc.sale_id = new.id or (sc.sale_id is null and sc.prop_key = coalesce(new.addr_key, 'sale:' || new.id::text))))
     and not exists (select 1 from public.for_sale_homes f where f.status = 'for_sale' and new.addr_key is not null and f.addr_key = new.addr_key)
     and not exists (select 1 from public.for_sale_homes f where f.status = 'for_sale' and new.listing_id is not null and f.listing_id = new.listing_id)
     and not exists (select 1 from public.for_sale_homes f where f.sale_id = new.id) then
    return null;
  end if;
  perform public.for_sale_sales_recheck(array[new.id]);
  return null;
end $$;
create trigger market_sales_for_sale after insert or update of listing_id, addr_key, sold_on, address, suburb on public.market_sales
  for each row execute function public.market_sales_for_sale();

-- after insert, update or delete on sale_corrections (Tim's Sales library corrections, made by agent_sale_correct and sales_correct_set,
-- which this never changes): the sales the correction applies to, as it was and as it is (its own sale; or, made on the property, every
-- sale of the property from that sale on), are matched again. Only the four fields matching reads (address, suburb, sold_on,
-- listing_id). Deferred to the end of the save, so a correction replaced in one save (cleared, then the new one added) is read once, as
-- it ends: a home is never let go in between.
create function public.sale_corrections_for_sale() returns trigger
language plpgsql security definer set search_path = public as $$
declare ids uuid[] := '{}'; r record;
begin
  for r in select * from (values (case when tg_op <> 'INSERT' then old.prop_key end, case when tg_op <> 'INSERT' then old.sale_id end,
        case when tg_op <> 'INSERT' then old.sold_on end, case when tg_op <> 'INSERT' then old.field end),
      (case when tg_op <> 'DELETE' then new.prop_key end, case when tg_op <> 'DELETE' then new.sale_id end,
        case when tg_op <> 'DELETE' then new.sold_on end, case when tg_op <> 'DELETE' then new.field end)) c(prop_key, sale_id, sold_on, field)
      where c.field in ('address', 'suburb', 'sold_on', 'listing_id') loop
    if r.sale_id is not null then ids := ids || r.sale_id;
    else
      ids := ids || coalesce((select array_agg(s.id) from public.market_sales s where s.addr_key = r.prop_key and s.sold_on >= r.sold_on), '{}')
        || coalesce((select array_agg(s.id) from public.market_sales s
             where s.id = case when r.prop_key ~ '^sale:[0-9a-f-]{36}$' then substr(r.prop_key, 6)::uuid end and s.sold_on >= r.sold_on), '{}');
    end if;
  end loop;
  select array_agg(distinct u) into ids from unnest(ids) u;
  perform public.for_sale_sales_recheck(ids);
  return null;
end $$;
create constraint trigger sale_corrections_for_sale after insert or update or delete on public.sale_corrections
  deferrable initially deferred for each row execute function public.sale_corrections_for_sale();

revoke all on function public.for_sale_src(text), public.for_sale_photos(uuid), public.for_sale_sales(uuid[]), public.for_sale_sale_fits(public.for_sale_homes, uuid, text, text, date),
  public.for_sale_sold_match(public.for_sale_homes, uuid), public.for_sale_json(public.for_sale_homes, jsonb), public.for_sale_rows_json(uuid[]), public.for_sale_homes_rules(),
  public.appraisal_comp_for_sale(), public.appraisal_media_for_sale(), public.for_sale_sales_recheck(uuid[]), public.market_sales_for_sale(), public.sale_corrections_for_sale(),
  public.for_sale_homes_released()
  from public, anon, authenticated;

-- ═══════════════ Tim's functions ═══════════════
-- the For-sale list page: { status, counts: { for_sale, sold, to_check, withdrawn }, total, page, size, rows } (never the offered rows: not
-- his until picked; nor an address he removed from a panel before ticking it: agent_for_sale_remove). The counts come from the table's
-- own columns; only the page's rows (50 at a time, as agent_sales_library) are drawn, with their sales read in one call
-- (for_sale_rows_json).
create function public.agent_for_sale_list(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; st text; q text; cnt jsonb; tot bigint; pg int; sz int := 50; ids uuid[];
  td date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  st := coalesce(nullif(lower(btrim(coalesce(f->>'status', ''))), ''), 'for_sale');
  if st not in ('for_sale', 'to_check', 'sold', 'withdrawn', 'all') then raise exception 'Choose For sale, To check, Sold, Withdrawn or All'; end if;
  q := lower(btrim(coalesce(f->>'q', '')));
  pg := greatest(0, coalesce(case when (f->>'page') ~ '^[0-9]{1,5}$' then (f->>'page')::int end, 0));
  -- Still for sale? (ask): for sale, and 12 weeks (84 days) since it was listed, last checked or joined the list, whichever is latest
  with m as (select h.id, h.status, h.listed_on, h.address,
      h.status = 'for_sale' and td - greatest(h.listed_on, h.checked_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= 84 ask,
      position(q in lower(h.address || ' ' || h.suburb)) > 0 hit
      from public.for_sale_homes h where h.status <> 'offered' and not (h.status = 'withdrawn' and coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed'))
  select jsonb_build_object('for_sale', count(*) filter (where m.status = 'for_sale'), 'sold', count(*) filter (where m.status = 'sold'),
      'to_check', count(*) filter (where m.ask), 'withdrawn', count(*) filter (where m.status = 'withdrawn')),
    count(*) filter (where (st = 'all' or (st = 'to_check' and m.ask) or m.status = st) and (q = '' or m.hit)),
    (select array_agg(z.id order by z.o) from (select y.id, row_number() over (order by y.ask desc, y.status = 'for_sale' desc, y.listed_on desc nulls last, y.address collate "C", y.id) o
        from m y where (st = 'all' or (st = 'to_check' and y.ask) or y.status = st) and (q = '' or y.hit)
        order by o offset pg * sz limit sz) z)
    into cnt, tot, ids from m;
  return jsonb_build_object('status', st, 'counts', cnt, 'total', tot, 'page', pg, 'size', sz, 'rows', public.for_sale_rows_json(ids));
end $$;

-- the Add panel on the Comparables screen: the homes a pack offered for this appraisal first (offered_for, or offered_for_more when the
-- pack found a home already offered for another appraisal), then this suburb and the suburbs joined with it as one, then the rest of the
-- homes for sale; never a row already on this appraisal. Each row: near ('here', 'suburb' or 'other') and new.
create function public.agent_for_sale_near(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a public.appraisal_views; sub text; subs text[]; rows_ jsonb; ids uuid[]; gs jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  sub := public.ap_suburb_name(coalesce(nullif(btrim(coalesce(a.setup->>'suburb', '')), ''), public.appraisal_addr_parts(coalesce(a.address, ''))->>'suburb', ''));
  subs := case when sub = '' then '{}'::text[] else public.appraisal_joined_suburbs(sub) end;
  with o as (select h.id, h.listed_on, h.address, case when h.status = 'offered' then 0 when lower(public.ap_suburb_name(h.suburb)) = any (select lower(z) from unnest(subs) z) then 1 else 2 end g
      from public.for_sale_homes h
     where (h.status = 'for_sale' or (h.status = 'offered' and (h.offered_for = a.id or a.id = any (h.offered_for_more))))
       and not exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id)),
  t as (select o.id, o.g, row_number() over (order by o.g, o.listed_on desc nulls last, o.address collate "C", o.id) n from o)
  select array_agg(t.id order by t.n), jsonb_object_agg(t.id::text, t.g) into ids, gs from t where t.n <= 80;
  select coalesce(jsonb_agg(z.e || jsonb_build_object('near', case (gs->>(z.e->>'id'))::int when 0 then 'here' when 1 then 'suburb' else 'other' end,
      'appraisals', (select count(distinct c.appraisal_id) from public.appraisal_comps c where c.for_sale_id = (z.e->>'id')::uuid and c.appraisal_id <> a.id)) order by z.o), '[]'::jsonb)
    into rows_ from jsonb_array_elements(public.for_sale_rows_json(ids)) with ordinality as z(e, o);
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
    if h.status not in ('offered', 'for_sale') then skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', case when h.status = 'sold' then 'It has sold'
      when h.field_sources->'withdrawn'->>'source' = 'auto' then 'It is on your list again under a newer listing' else 'You marked it withdrawn' end); continue; end if;
    if exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id) then skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', 'It is already on this appraisal'); continue; end if;
    -- an address Tim typed in whose details Claude hasn't loaded yet: nothing to copy
    if h.status = 'offered' and h.fill_asked_at is not null then skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', 'Its details are still loading'); continue; end if;
    -- a method the wording guard would refuse is left out (the guard would otherwise refuse the whole comparable)
    m := case when public.appraisal_wording_problem(to_jsonb(h.method)) = '' then h.method else '' end;
    pos := pos + 1;
    begin
      insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv,
          agency, ad_text, source, source_url, gathered_at, for_sale_id)
        values (a.id, pos, 'listed', h.address, h.suburb, h.price, h.listed_on, m, h.bedrooms, h.bathrooms, h.living_areas, h.floor_m2, h.land_m2, h.cv,
          h.agency, h.ad_text, case h.source when 'relab' then 'relab' when 'reinz' then 'reinz' when 'tim' then 'tim' else 'other' end, h.source_url, h.gathered_at, h.id)
        returning id into cid;
      -- ticked: an offered home is Tim's now (for_sale_homes_rules clears what it was offered for, and marks it sold if its sale is filed)
      if h.status = 'offered' then update public.for_sale_homes set status = 'for_sale' where id = h.id; end if;
    exception when unique_violation then
      pos := pos - 1; skipped := skipped || jsonb_build_object('id', i, 'address', h.address, 'why', 'It was being added at the same moment. Open the list again'); continue;
    end;
    ph := public.for_sale_photos(h.id);
    select media || coalesce(jsonb_agg(jsonb_build_object('comp', cid, 'from', x #>> '{}') order by o), '[]'::jsonb) into media from jsonb_array_elements(ph) with ordinality as e(x, o);
    out_ := out_ || jsonb_build_object('id', cid, 'for_sale_id', h.id, 'address', h.address, 'photos', jsonb_array_length(ph));
  end loop;
  return jsonb_build_object('appraisal_id', a.id, 'comps', out_, 'media', media, 'skipped', skipped);
end $$;

-- Tim's corrections (the address and suburb too) and private note, and his answers: still (checked today), withdrawn, back (on the market
-- again: from withdrawn, or from sold when the sale it was marked with isn't this home's, which is then never used to mark it sold again).
-- for_sale_homes_rules then matches a home for sale afresh, so a listing number, date or address that fits a filed sale marks it sold.
create function public.agent_for_sale_save(p_id uuid, p_fields jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare h public.for_sale_homes; f jsonb := case when jsonb_typeof(p_fields) = 'object' then p_fields else '{}'::jsonb end; fs jsonb; k text; at_ timestamptz := now();
  ans text; v jsonb; prob text; td date := (now() at time zone 'Pacific/Auckland')::date; cn text; moved boolean := false;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into h from public.for_sale_homes where id = p_id for update;
  if not found then raise exception 'That home isn''t on the list'; end if;
  if exists (select 1 from jsonb_object_keys(f) x where x not in ('address', 'suburb', 'method', 'price', 'listed_on', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv',
      'agency', 'ad_text', 'listing_id', 'source_url', 'note', 'answer')) then raise exception 'That can''t be changed here'; end if;
  fs := h.field_sources;
  for k, v in select e.key, e.value from jsonb_each(f) e where e.key not in ('note', 'answer') loop
    case k
      when 'address' then h.address := btrim(regexp_replace(coalesce(public.appraisal_pack_text(v, 400), ''), '\s+', ' ', 'g'));
        if length(h.address) < 3 or length(h.address) > 300 then raise exception 'Type the address (3 to 300 characters)'; end if;
        moved := true;
      when 'suburb' then h.suburb := btrim(regexp_replace(coalesce(public.appraisal_pack_text(v, 100), ''), '\s+', ' ', 'g')); moved := true;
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
    h.status := 'withdrawn';
    fs := fs || jsonb_build_object('withdrawn', jsonb_build_object('source', 'tim', 'at', at_));
  elsif ans = 'back' then
    if h.status not in ('withdrawn', 'sold') then raise exception 'Only a withdrawn or sold home can come back on the market'; end if;
    if h.status = 'sold' then
      -- not this home's sale: kept off it for good (not_sale_ids), and the field_sources record says Tim unmarked it
      if h.sale_id is not null and not (h.sale_id = any (h.not_sale_ids)) then h.not_sale_ids := h.not_sale_ids || h.sale_id; end if;
      fs := fs || jsonb_build_object('sold', jsonb_build_object('source', 'tim', 'at', at_, 'unmarked', h.sale_id));
      h.sale_id := null; h.sold_marked_at := null;
    end if;
    h.status := 'for_sale'; h.checked_on := td;
  elsif ans <> '' then raise exception 'Answer still, withdrawn or back';
  end if;
  -- two homes on the market never share an address
  if h.status in ('offered', 'for_sale') and exists (select 1 from public.for_sale_homes x where x.id <> h.id and x.status in ('offered', 'for_sale')
      and x.addr_key = public.sales_addr_key(h.address, h.suburb)) then
    if moved then raise exception 'Another home on your list has that address'; end if;
    raise exception 'This home is already on the list again';
  end if;
  begin
    update public.for_sale_homes set address = h.address, suburb = h.suburb, method = h.method, price = h.price, listed_on = h.listed_on, bedrooms = h.bedrooms, bathrooms = h.bathrooms,
        living_areas = h.living_areas, floor_m2 = h.floor_m2, land_m2 = h.land_m2, cv = h.cv, agency = h.agency, ad_text = h.ad_text, listing_id = h.listing_id,
        source_url = h.source_url, note = h.note, status = h.status, checked_on = h.checked_on, sale_id = h.sale_id, sold_marked_at = h.sold_marked_at,
        not_sale_ids = h.not_sale_ids, field_sources = fs
      where id = h.id;
  exception when unique_violation then
    -- a second tap at the same moment (or another row saved just now) took the listing number or the address first
    get stacked diagnostics cn = constraint_name;
    raise exception '%', case when cn = 'for_sale_homes_listing_key' then 'Another home on the list has that listing number' else 'Another home on your list has that address' end;
  end;
  return public.for_sale_rows_json(array[h.id])->0;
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
  begin d_at := coalesce(public.appraisal_pack_ts(p_pack->'gathered_at'), now());
  exception when others then raise exception 'The date the pack was gathered must be a date and time'; end;
  for c in select value from jsonb_array_elements(p_pack->'comps') loop
    i := i + 1; addr := '';
    begin
      -- each reason a home is left out is said in plain words (the field's own name, as on the list page), never the database's
      if jsonb_typeof(c) <> 'object' then raise exception 'It isn''t written as a home'; end if;
      st := coalesce(lower(public.appraisal_pack_text(c->'status', 20)), 'sold');
      if st <> 'listed' then not_listed := not_listed + 1; continue; end if;
      addr := regexp_replace(coalesce(public.appraisal_pack_text(c->'address', 400), ''), '\s+', ' ', 'g');
      if length(addr) < 3 then raise exception 'It has no address'; end if;
      if length(addr) > 300 then raise exception 'Its address is too long'; end if;
      src := coalesce(lower(public.appraisal_pack_text(c->'source', 20)), d_src);
      src := case when src in ('relab', 'reinz', 'tim') then src else 'report' end;
      select coalesce(public.appraisal_pack_text(c->'suburb', 100), '') as suburb, public.appraisal_pack_num(c->'price', 1, 999999999, 'The price')::integer as price,
        public.appraisal_pack_date(c->'listed_on', 'The date listed') as listed_on, public.appraisal_pack_text(c->'method', 100) as method,
        public.appraisal_pack_num(c->'bedrooms', 0, 50, 'Bedrooms')::integer as bedrooms, round(public.appraisal_pack_num(c->'bathrooms', 0, 50, 'Bathrooms'), 1) as bathrooms,
        public.appraisal_pack_num(c->'living_areas', 0, 9, 'Living areas')::smallint as living_areas,
        round(public.appraisal_pack_num(c->'floor_m2', 0.1, 99999, 'The floor area'), 1) as floor_m2, round(public.appraisal_pack_num(c->'land_m2', 0.1, 99999999, 'The land area'), 1) as land_m2,
        public.appraisal_pack_num(c->'cv', 1, 999999999, 'The capital value')::integer as cv, public.appraisal_pack_text(c->'agency', 150) as agency, public.appraisal_pack_text(c->'ad_text', 8000) as ad_text,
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
            -- a home already offered for another appraisal stays offered for it, and is offered for this one too (offered_for_more), so it
            -- shows on both panels until Tim ticks it on one; a home for sale is matched afresh by for_sale_homes_rules (a new listing
            -- number may find its sale), so its status is read back
            offered_for = case when h.status = 'offered' then coalesce(h.offered_for, a.id) end,
            offered_for_more = case when h.status = 'offered' and coalesce(h.offered_for, a.id) <> a.id and not (a.id = any (h.offered_for_more))
              then h.offered_for_more || a.id else h.offered_for_more end,
            gathered_at = greatest(h.gathered_at, x.gathered_at)
          where id = h.id returning * into h;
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
    exception
      when unique_violation then skipped := skipped || jsonb_build_object('n', i, 'address', addr, 'why', 'It was being added to your list at the same moment. Bring the pack in again');
      -- our own reasons (raise exception, and the pack readers' "The price must be a number" and the like) as they are; a figure the
      -- list's checks refuse, and anything else, in plain words
      when raise_exception then skipped := skipped || jsonb_build_object('n', i, 'address', addr, 'why',
        case when sqlerrm like 'gathered_at %' then 'The date it was gathered must be a date and time' else sqlerrm end);
      when check_violation or not_null_violation or numeric_value_out_of_range or string_data_right_truncation or invalid_text_representation
        or invalid_datetime_format or datetime_field_overflow then
        skipped := skipped || jsonb_build_object('n', i, 'address', addr, 'why', 'One of its figures is outside what the list can keep');
      when others then skipped := skipped || jsonb_build_object('n', i, 'address', addr, 'why', 'It couldn''t be read');
    end;
  end loop;
  return jsonb_build_object('added', added, 'known', known, 'not_listed', not_listed, 'skipped', skipped, 'ids', ids);
end $$;

-- "Type in the addresses" (Tim, 17 December 2026: "i would like to be able to type in addresses and have all the details loaded into the
-- report"): each address Tim typed for this appraisal (one per line, up to 20) is filed as offered for it and marked waiting for Claude
-- to load its details from Relab (fill_asked_at), when he pastes "Load my homes for sale". The suburb is the part after the
-- last comma (a city, postcode or country after it is left off); an address that doesn't make a property key without it is refused
-- with an example. An address already open on the list: one for sale is not added again (reported as already on the list, and whether
-- it is already on this appraisal); one only offered with its figures already there (at least one number or date) is offered for this
-- appraisal too and reported as already there (offered: the panel ticks it ready), never asked again; one only offered and still
-- waiting, not found, or with no figure at all is asked for
-- again, and offered for this appraisal too (offered_for_more). Only on an appraisal being prepared (draft or ready), as Claude's run
-- loads only for those: else "Make an updated version to add homes". Each address is its own step, so one refused never stops the
-- others; every reason in plain words.
create function public.agent_for_sale_request(p_appraisal uuid, p_addresses text[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; typed text; addr text; sub text; segs text[]; n int; k text; h public.for_sale_homes; seen text[] := '{}'; nid uuid;
  asked jsonb := '[]'::jsonb; already jsonb := '[]'::jsonb; refused jsonb := '[]'::jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  -- only while it is being prepared (draft or ready), as Claude's run (agent_for_sale_waiting, agent_for_sale_fill) loads only for those
  if a.status not in ('draft', 'ready') then raise exception 'This appraisal isn''t being prepared any more. Make an updated version to add homes'; end if;
  if p_addresses is null or not exists (select 1 from unnest(p_addresses) x where btrim(coalesce(x, '')) <> '') then raise exception 'Type at least one address'; end if;
  if (select count(*) from unnest(p_addresses) x where btrim(coalesce(x, '')) <> '') > 20 then raise exception 'At most 20 addresses at once'; end if;
  foreach typed in array p_addresses loop
    typed := btrim(regexp_replace(coalesce(typed, ''), '\s+', ' ', 'g'));
    continue when typed = '';
    begin
      if length(typed) < 3 or length(typed) > 300 then raise exception 'Type the address (3 to 300 characters)'; end if;
      segs := regexp_split_to_array(typed, '\s*,\s*');
      n := cardinality(segs);
      while n > 1 and lower(segs[n]) ~ '^((dunedin( city)?|new zealand|nz|otago|aotearoa)\s*)?([0-9]{4})?$' loop n := n - 1; end loop;
      if n < 2 then raise exception 'Add the suburb, e.g. 14 Sample Street, Saint Clair'; end if;
      sub := btrim(regexp_replace(segs[n], '\s+[0-9]{4}$', ''));
      addr := array_to_string(segs[1:n - 1], ', ');
      k := public.sales_addr_key(addr, sub);
      if k is null or length(addr) < 3 then raise exception 'Add the suburb, e.g. 14 Sample Street, Saint Clair'; end if;
      if length(sub) > 100 then raise exception 'The suburb is too long'; end if;
      continue when k = any (seen);   -- typed twice: once is enough
      seen := seen || k;
      select * into h from public.for_sale_homes where addr_key = k and status in ('offered', 'for_sale') for update;
      if found and h.status = 'for_sale' then
        already := already || jsonb_build_object('typed', typed, 'id', h.id, 'address', h.address, 'suburb', h.suburb,
          'on_this', exists (select 1 from public.appraisal_comps c where c.appraisal_id = a.id and c.for_sale_id = h.id));
      elsif found and h.fill_asked_at is null and coalesce(h.field_sources->'fill'->>'not_found', '') <> 'true'
          and num_nonnulls(h.price, h.listed_on, h.bedrooms, h.bathrooms, h.living_areas, h.floor_m2, h.land_m2, h.cv) > 0 then
        -- only offered, with its figures already there (a pack's, or loaded before: at least one number or date, as a fill needs):
        -- never asked again (that would hide its figures until Claude's next run); offered for this appraisal too, and reported as
        -- already there, ready to tick (offered)
        update public.for_sale_homes set
            offered_for_more = case when coalesce(offered_for, a.id) <> a.id and not (a.id = any (offered_for_more)) then offered_for_more || a.id else offered_for_more end,
            offered_for = coalesce(offered_for, a.id)
          where id = h.id;
        already := already || jsonb_build_object('typed', typed, 'id', h.id, 'address', h.address, 'suburb', h.suburb, 'on_this', false, 'offered', true);
      elsif found then
        -- only offered, still waiting, not found, or with no figure at all (words only): asked for again, and offered for this appraisal too
        update public.for_sale_homes set fill_asked_at = now(), field_sources = field_sources - 'fill', offered_for = coalesce(offered_for, a.id),
            offered_for_more = case when coalesce(offered_for, a.id) <> a.id and not (a.id = any (offered_for_more)) then offered_for_more || a.id else offered_for_more end
          where id = h.id;
        asked := asked || jsonb_build_object('typed', typed, 'id', h.id, 'address', h.address, 'suburb', h.suburb, 'known', true);
      else
        insert into public.for_sale_homes (address, suburb, status, offered_for, source, fill_asked_at)
          values (addr, sub, 'offered', a.id, 'tim', now()) returning id into nid;
        asked := asked || jsonb_build_object('typed', typed, 'id', nid, 'address', addr, 'suburb', sub, 'known', false);
      end if;
    exception
      when unique_violation then refused := refused || jsonb_build_object('typed', typed, 'why', 'It was being added to your list at the same moment. Load their details again');
      when raise_exception then refused := refused || jsonb_build_object('typed', typed, 'why', sqlerrm);
      when others then refused := refused || jsonb_build_object('typed', typed, 'why', 'It couldn''t be read');
    end;
  end loop;
  return jsonb_build_object('appraisal_id', a.id, 'asked', asked, 'already', already, 'refused', refused);
end $$;

-- For Claude's run (onboarding/FOR-SALE-LOAD-RUN.md, when Tim pastes "Load my homes for sale"): every address Tim typed that is still
-- waiting for its details (offered, fill_asked_at set), on an appraisal still being prepared (draft or ready: offered_for, else the
-- first of offered_for_more), oldest first: id, address, suburb and that appraisal. Never a sweep: only what Tim typed.
create function public.agent_for_sale_waiting() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'address', w.address, 'suburb', w.suburb, 'appraisal_id', w.ap) order by w.fill_asked_at, w.id), '[]'::jsonb) into res
    from (select h.id, h.address, h.suburb, h.fill_asked_at,
        (select u.x from unnest(array[h.offered_for] || h.offered_for_more) with ordinality as u(x, o) join public.appraisal_views v on v.id = u.x
          where v.status in ('draft', 'ready') order by u.o limit 1) ap
      from public.for_sale_homes h where h.status = 'offered' and h.fill_asked_at is not null) w
   where w.ap is not null;
  return res;
end $$;

-- Claude's run fills one waiting address with what Relab shows (p_source relab; reinz kept for when REINZ has been checked as a
-- source): the listing's figures, each marked with that source (field_sources), the source and when it was gathered, and where it was
-- loaded from (field_sources.fill { source, at, not_found false }: the panel says "Loaded from Relab"); fill_asked_at cleared, so it
-- shows on the panel as New, to tick. A field Tim corrected is never overwritten (reported as kept). A listing number another row
-- already has is left off (reported). A fill with nothing in it (no number or date: price, listed_on, bedrooms, bathrooms, living_areas,
-- floor_m2, land_m2 or cv) is refused: "Nothing was read for it: mark it not found instead"; a listing date in the future is refused
-- as on Tim's own save, and one over 12 months ago as not a current listing. Or { "not_found": true, "why": "..." }:
-- marked not found with Claude's reason (field_sources.fill; with no reason, "Not found on Relab", or REINZ), so the panel says "Not
-- found: why" (or "Couldn't load: why" for a reason that isn't a not-found one) and offers "Type it in" and "Remove". The same checks and plain words as agent_for_sale_offer; a figure the list's checks
-- refuse is said plainly, never the database's message. Nothing reaches an appraisal here: the row stays offered until Tim ticks it.
create function public.agent_for_sale_fill(p_id uuid, p_fields jsonb, p_source text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare h public.for_sale_homes; f jsonb := case when jsonb_typeof(p_fields) = 'object' then p_fields end; src text := lower(btrim(coalesce(p_source, ''))); x record; mth text;
  inc jsonb; fs jsonb; fld text; filled text[] := '{}'; kept text[] := '{}'; lid text; lid_off boolean := false; at_ timestamptz := now(); why text;
  td date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if src not in ('reinz', 'relab') then raise exception 'Say where the details came from: reinz or relab'; end if;
  if f is null then raise exception 'The details must be written as fields'; end if;
  select * into h from public.for_sale_homes where id = p_id for update;
  if not found then raise exception 'That home isn''t on the list'; end if;
  if h.status <> 'offered' or h.fill_asked_at is null then raise exception 'That home isn''t waiting for its details'; end if;
  if not exists (select 1 from public.appraisal_views v where v.id = any (array[h.offered_for] || h.offered_for_more) and v.status in ('draft', 'ready')) then
    raise exception 'Its appraisal isn''t being prepared any more, so its details aren''t needed';
  end if;
  if exists (select 1 from jsonb_object_keys(f) q where q not in ('method', 'price', 'listed_on', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv',
      'agency', 'ad_text', 'listing_id', 'source_url', 'not_found', 'why')) then raise exception 'That can''t be filled here'; end if;
  if f->'not_found' = 'true'::jsonb then
    why := coalesce(public.appraisal_pack_text(f->'why', 300), 'Not found on ' || case src when 'reinz' then 'REINZ' else 'Relab' end);
    update public.for_sale_homes set fill_asked_at = null,
        field_sources = field_sources || jsonb_build_object('fill', jsonb_build_object('source', src, 'at', at_, 'not_found', true, 'why', why))
      where id = h.id;
    return jsonb_build_object('id', h.id, 'not_found', true, 'why', why);
  end if;
  select public.appraisal_pack_num(f->'price', 1, 999999999, 'The price')::integer as price, public.appraisal_pack_date(f->'listed_on', 'The date listed') as listed_on,
    public.appraisal_pack_text(f->'method', 100) as method, public.appraisal_pack_num(f->'bedrooms', 0, 50, 'Bedrooms')::integer as bedrooms,
    round(public.appraisal_pack_num(f->'bathrooms', 0, 50, 'Bathrooms'), 1) as bathrooms, public.appraisal_pack_num(f->'living_areas', 0, 9, 'Living areas')::smallint as living_areas,
    round(public.appraisal_pack_num(f->'floor_m2', 0.1, 99999, 'The floor area'), 1) as floor_m2, round(public.appraisal_pack_num(f->'land_m2', 0.1, 99999999, 'The land area'), 1) as land_m2,
    public.appraisal_pack_num(f->'cv', 1, 999999999, 'The capital value')::integer as cv, public.appraisal_pack_text(f->'agency', 150) as agency,
    public.appraisal_pack_text(f->'ad_text', 8000) as ad_text, public.appraisal_pack_url(f->'source_url') as url, public.appraisal_pack_text(f->'listing_id', 200) as listing_id
    into x;
  -- as Tim's own save (agent_for_sale_save): a listing date is today or earlier
  if x.listed_on > td then raise exception 'The date listed can''t be in the future'; end if;
  -- an old listing is never filed as current: listed more than 12 months ago (Claude's run already takes only a listing from the last
  -- 6 months)
  if x.listed_on < (td - interval '12 months')::date then
    raise exception 'The date listed is over 12 months ago, so it isn''t a current listing: mark it not found instead';
  end if;
  mth := x.method;
  if mth is not null and public.appraisal_wording_problem(to_jsonb(mth)) <> '' then mth := null; end if;
  inc := jsonb_strip_nulls(jsonb_build_object('method', mth, 'price', x.price, 'listed_on', x.listed_on, 'bedrooms', x.bedrooms, 'bathrooms', x.bathrooms,
    'living_areas', x.living_areas, 'floor_m2', x.floor_m2, 'land_m2', x.land_m2, 'cv', x.cv, 'agency', x.agency, 'ad_text', x.ad_text, 'source_url', x.url));
  -- nothing read: at least one number or date (price, listed_on, bedrooms, bathrooms, living_areas, floor_m2, land_m2, cv); words alone
  -- (method, agency, ad_text), a link or a listing number are not a reading: never filed as loaded with nothing to tick
  if num_nonnulls(x.price, x.listed_on, x.bedrooms, x.bathrooms, x.living_areas, x.floor_m2, x.land_m2, x.cv) = 0 then
    raise exception 'Nothing was read for it: mark it not found instead';
  end if;
  -- where it was loaded from (the panel says "Loaded from Relab")
  fs := (h.field_sources - 'fill') || jsonb_build_object('fill', jsonb_build_object('source', src, 'at', at_, 'not_found', false));
  for fld in select q.key from jsonb_each(inc) q order by q.key loop
    if coalesce(fs->fld->>'corrected', '') = 'true' then kept := kept || fld; continue; end if;   -- Tim's correction always stays
    filled := filled || fld;
    fs := fs || jsonb_build_object(fld, jsonb_build_object('source', src, 'at', at_));
  end loop;
  h := jsonb_populate_record(h, (select coalesce(jsonb_object_agg(q.key, q.value), '{}'::jsonb) from jsonb_each(inc) q where q.key = any (filled)));
  -- the listing number: kept when Tim corrected it, left off when another row on the list already has it
  lid := x.listing_id;
  if lid is not null then
    if coalesce(fs->'listing_id'->>'corrected', '') = 'true' then kept := kept || 'listing_id'::text; lid := h.listing_id;
    elsif exists (select 1 from public.for_sale_homes y where y.listing_id = lid and y.id <> h.id) then lid_off := true; lid := h.listing_id;
    else filled := filled || 'listing_id'::text; fs := fs || jsonb_build_object('listing_id', jsonb_build_object('source', src, 'at', at_));
    end if;
  else lid := h.listing_id;
  end if;
  begin
    update public.for_sale_homes set method = h.method, price = h.price, listed_on = h.listed_on, bedrooms = h.bedrooms, bathrooms = h.bathrooms, living_areas = h.living_areas,
        floor_m2 = h.floor_m2, land_m2 = h.land_m2, cv = h.cv, agency = coalesce(h.agency, ''), ad_text = coalesce(h.ad_text, ''), source_url = h.source_url, listing_id = lid,
        source = src, gathered_at = at_, field_sources = fs, fill_asked_at = null
      where id = h.id;
  exception
    when unique_violation then raise exception 'Another home on the list has that listing number';
    when check_violation or not_null_violation or numeric_value_out_of_range or string_data_right_truncation or invalid_text_representation
      or invalid_datetime_format or datetime_field_overflow then raise exception 'One of its figures is outside what the list can keep';
  end;
  return jsonb_build_object('id', h.id, 'not_found', false, 'filled', to_jsonb(filled), 'kept', to_jsonb(kept), 'listing_id_left_off', lid_off);
end $$;

-- "Remove" on the panel, on an address Tim typed that is still waiting for its details or was not found (a mistyped one, or one he no
-- longer wants): offered for other appraisals too, it is only taken off this appraisal's panel; else it is set withdrawn, recorded as
-- Tim's doing (field_sources.withdrawn { source tim, at, why removed }), its listing number (if a pack gave one) let go so a later pack or
-- load can use it, and it is never on the For-sale list page (it was never his). An offered row is never matched to a sale, and a
-- withdrawn one never is either. Refused plainly: an appraisal no longer being prepared (draft or ready only, as typing), a row that
-- isn't offered for this appraisal, one already ticked (on the list: mark it withdrawn there), and one with its figures (tick it, or
-- leave it).
create function public.agent_for_sale_remove(p_appraisal uuid, p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; h public.for_sale_homes; rest uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  -- only while it is being prepared (draft or ready), as typing an address (agent_for_sale_request), in words for removing
  if a.status not in ('draft', 'ready') then raise exception 'This appraisal isn''t being prepared any more. Make an updated version to change its homes'; end if;
  select * into h from public.for_sale_homes where id = p_id for update;
  if not found then raise exception 'That home isn''t on the list'; end if;
  if h.status = 'withdrawn' and coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed' then raise exception 'That address has been removed already'; end if;
  if h.status <> 'offered' then raise exception 'It is on your For-sale list now. Mark it withdrawn there instead'; end if;
  if not (h.offered_for is not distinct from a.id or a.id = any (h.offered_for_more)) then raise exception 'That home isn''t offered for this appraisal'; end if;
  if h.fill_asked_at is null and coalesce(h.field_sources->'fill'->>'not_found', '') <> 'true' then
    raise exception 'Only an address still loading, or not found, can be removed here';
  end if;
  -- the other appraisals it is offered for (in order), this one left out
  select coalesce(array_agg(u.x order by u.o), '{}') into rest from unnest(array[h.offered_for] || h.offered_for_more) with ordinality as u(x, o) where u.x is not null and u.x <> a.id;
  if cardinality(rest) > 0 then
    update public.for_sale_homes set offered_for = rest[1], offered_for_more = rest[2:] where id = h.id;
    return jsonb_build_object('id', h.id, 'removed', 'here');
  end if;
  update public.for_sale_homes set status = 'withdrawn', listing_id = null,
      field_sources = field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'tim', 'at', now(), 'why', 'removed'))
    where id = h.id;
  return jsonb_build_object('id', h.id, 'removed', 'list');
end $$;

-- Needs you: a home for sale on an appraisal still being prepared (draft or ready: never one presented, archived or sent) that has sold,
-- until "Leave it" or the swap, with the sale from the library: every sale read in ONE sales_library_read call, none when nothing has sold
create function public.agent_for_sale_needs() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb; sids uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select array_agg(distinct h.sale_id) into sids
    from public.for_sale_homes h join public.appraisal_comps c on c.for_sale_id = h.id join public.appraisal_views v on v.id = c.appraisal_id
   where h.status = 'sold' and h.sale_id is not null and c.status = 'listed' and c.sold_seen_at is null and v.status in ('draft', 'ready');
  if sids is null then return '[]'::jsonb; end if;
  with s as (select x.id, x.sold_on, x.price, x.source, x.from_comps from public.sales_library_read('tim', sids) x)
  select coalesce(jsonb_agg(jsonb_build_object('comp_id', c.id, 'appraisal_id', v.id, 'home', v.address, 'address', c.address, 'for_sale_id', h.id,
      'sale_id', s.id, 'sold_on', s.sold_on, 'price', s.price, 'source', s.source, 'from_comps', s.from_comps, 'marked_at', h.sold_marked_at)
      order by h.sold_marked_at desc, v.address collate "C", c.position, c.id), '[]'::jsonb) into res
    from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id join public.for_sale_homes h on h.id = c.for_sale_id join s on s.id = h.sale_id
   where v.status in ('draft', 'ready') and c.status = 'listed' and c.sold_seen_at is null and h.status = 'sold';
  return res;
end $$;

-- "Show it as a recent sale": the comparable becomes the sale (054's linked-comparable rule takes the library's figures); its place in
-- Tim's order and his wording are kept
create function public.agent_comp_for_sale_swap(p_comp uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; h public.for_sale_homes; vs text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  select v.status into vs from public.appraisal_views v where v.id = c.appraisal_id;
  if vs = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if vs is distinct from 'draft' and vs is distinct from 'ready' then raise exception 'This appraisal isn''t a draft any more, so its comparables are left as they are'; end if;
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
declare c public.appraisal_comps; vs text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  select v.status into vs from public.appraisal_views v where v.id = c.appraisal_id;
  if vs = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if vs is distinct from 'draft' and vs is distinct from 'ready' then raise exception 'This appraisal isn''t a draft any more, so its comparables are left as they are'; end if;
  update public.appraisal_comps set sold_seen_at = now() where id = c.id;
  return jsonb_build_object('id', c.id, 'sold_seen_at', now());
end $$;

revoke all on function public.agent_for_sale_list(jsonb), public.agent_for_sale_near(uuid), public.agent_comp_from_for_sale(uuid, uuid[]), public.agent_for_sale_save(uuid, jsonb),
  public.agent_for_sale_offer(uuid, jsonb), public.agent_for_sale_request(uuid, text[]), public.agent_for_sale_waiting(), public.agent_for_sale_fill(uuid, jsonb, text),
  public.agent_for_sale_remove(uuid, uuid), public.agent_for_sale_needs(), public.agent_comp_for_sale_swap(uuid), public.agent_comp_sold_seen(uuid) from public, anon;
grant execute on function public.agent_for_sale_list(jsonb), public.agent_for_sale_near(uuid), public.agent_comp_from_for_sale(uuid, uuid[]), public.agent_for_sale_save(uuid, jsonb),
  public.agent_for_sale_offer(uuid, jsonb), public.agent_for_sale_request(uuid, text[]), public.agent_for_sale_waiting(), public.agent_for_sale_fill(uuid, jsonb, text),
  public.agent_for_sale_remove(uuid, uuid), public.agent_for_sale_needs(), public.agent_comp_for_sale_swap(uuid), public.agent_comp_sold_seen(uuid) to authenticated;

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
