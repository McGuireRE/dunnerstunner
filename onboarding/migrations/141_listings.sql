-- 141 (holding number): new listings from Tim's alert emails, and the 5-5-10 doors round them (LISTINGS-PLAN.md; Tim, "Build it, as recommended",
-- 8:46am NZDT 3 January 2027). NOT applied. Needs 111 and 139. Additive. Undo: 141_listings_undo.sql.
--
-- WHAT IT IS
--   Each new listing in an alert email Tim is sent is a row of the For-sale list he already has (for_sale_homes, 067), source "alert". Nothing here reads
--   either website. Facts only: a home with anything else on it (a photo, an agent, advert words) is refused, not trimmed; the email's other homes are filed.
--   listing_alerts     one row an email: the site, the email's own id, when it came, how many it said, how many were read, how many of those couldn't be kept. undone_at: taken back.
--   listing_sightings  which email said which home, where it is advertised, and its price in the email's own words. Append only. alert_id is empty for one Tim typed.
--                      made: this email is why the home is on the list. A home with a sighting that wasn't taken back is FOLLOWED (listing_followed).
--   door_runs          one door knock round a listing: the doors as worked out when it started. One unfinished run a listing.
--   door_knocks        each tap at a door. Append only; the newest by the time it was tapped is that door's. met_key is the meeting's own key
--                      (crm_communications.client_key): with no signal the meeting has no id yet when the door is tapped, so its key is what ties the two,
--                      whichever arrives first.
--   listing_settings   the suburbs he works, and when he last looked. (Looked first: no settings table here is general; each engine has its own one row.)
--   No key here points at a person, a home's file or a lead, so 097's double_known is as it was.
--
-- AN ALERT HOME AND THE REST OF THE PORTAL (every reader of for_sale_homes, by what it does now)
--   agent_for_sale_near      CHANGED: after everything he put on the list himself, and only in the appraisal's suburb and those joined with it (near "alert").
--   agent_for_sale_list      CHANGED: there, with a filter (from: mine | alert); never in "To check", as Haven't sold asks it once.
--   for_sale_json            CHANGED: ask is false for a followed home, for the same reason.
--   agent_for_sale_offer, agent_for_sale_request   CHANGED: an alert home he asks for by name is his from then on (source), so it shows on the panel wherever it is.
--   agent_comp_from_for_sale, appraisal_comp_for_sale, agent_for_sale_save, _needs, _fill, _remove, _waiting, the sale matching (067), tenure (117), agent_person_interest (099)
--                            as they were: they act only on a home he ticks, types or taps, or mark it sold when its sale is filed.
--
-- DO NOT CONTACT. door_marks is the one place that says which doors are left out. It is asked when the doors are drawn and each time a run opens, never
--   read from the run. A door it can't read for certain is out. A mark it can't read for certain is every door it could be: its number, and the street's main word. It goes by number and street, not suburb: two sources rarely spell a boundary suburb the same way, and a door left out for nothing is the lesser fault.
--   It looks at: outreach_stops by address and by name; anybody tied to the home who is marked do not contact or has died, is LockedOn's mark or is being asked about,
--   or has a stop on them; letters already filed there that are held; and LockedOn's marked rows still waiting in To check. The answer says "out" and nothing of why.
--
-- LOCKS. One advisory lock (public.listings) for filing, undoing and starting a run, tried for, never waited on. A home's row is then taken nowait.

set local lock_timeout = '5s';   -- it waits behind nothing for long: what is in use is left, and it is run again
do $guard$
begin
  if to_regprocedure('public.claude_do(text, text, jsonb)') is null or to_regprocedure('public.for_sale_rows_json(uuid[])') is null or to_regprocedure('public.outreach_stop_level(text[], text, text[], text[], text)') is null then raise exception '141 needs 067, 103 and 111 first'; end if;
end $guard$;

alter table public.for_sale_homes drop constraint for_sale_homes_source_check, add constraint for_sale_homes_source_check check (source in ('relab', 'reinz', 'report', 'tim', 'comp', 'alert'));
alter table public.claude_filings drop constraint claude_filings_kind_check, add constraint claude_filings_kind_check check (kind in ('note', 'contact', 'step', 'lead', 'entry', 'ask', 'listings'));

create table public.listing_settings (
  id boolean primary key default true check (id),
  suburbs text[] not null default '{}' check (cardinality(suburbs) <= 40),
  looked_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
insert into public.listing_settings (suburbs) select array_agg(public.report_suburb(u.x) order by u.o) from unnest(array['Maori Hill', 'Glenleith', 'Dalmore', 'Pine Hill', 'Liberton', 'Saint Clair']) with ordinality u(x, o);

create table public.listing_alerts (
  id uuid primary key default gen_random_uuid(),
  site text not null check (site in ('realestate', 'trademe')),
  email_id text not null check (email_id ~ '^[!-~]{1,200}$'),
  received_at timestamptz not null,
  said int check (said between 0 and 1000),
  listed int not null check (listed between 0 and 60),       -- how many homes were read from it
  refused int not null default 0 check (refused between 0 and listed),   -- of those, how many couldn't be read, so aren't here
  created_at timestamptz not null default now(),
  undone_at timestamptz
);
create unique index listing_alerts_email on public.listing_alerts (site, email_id) where undone_at is null;   -- one taken back can be filed again
create index listing_alerts_received on public.listing_alerts (received_at desc);

create table public.listing_sightings (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.for_sale_homes(id),
  alert_id uuid references public.listing_alerts(id),
  site text not null check (site in ('realestate', 'trademe', 'hand')),
  seen_at timestamptz not null,
  method text not null default '' check (length(method) <= 100),
  price_words text not null default '' check (length(price_words) <= 100),
  home_type text not null default '' check (length(home_type) <= 60),
  link text check (link ~ '^https://(www\.)?(realestate\.co\.nz|trademe\.co\.nz)/' and length(link) <= 500),
  made boolean not null default false,
  created_at timestamptz not null default now(),
  check ((alert_id is null) = (site = 'hand'))
);
create unique index listing_sightings_once on public.listing_sightings (home_id, alert_id) where alert_id is not null;
create unique index listing_sightings_hand on public.listing_sightings (home_id) where alert_id is null;
create index listing_sightings_alert on public.listing_sightings (alert_id);
create index listing_sightings_link on public.listing_sightings (link) where link is not null;

create table public.door_runs (
  id uuid primary key default gen_random_uuid(),
  home_id uuid references public.for_sale_homes(id),
  suburb text not null default '' check (length(suburb) <= 100),
  size int not null check (size in (20, 30)),
  guess boolean not null default false,      -- the council didn't answer, so the numbers are a guess
  doors jsonb not null check (jsonb_typeof(doors) = 'array' and jsonb_array_length(doors) between 1 and 40),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  client_key text not null unique check (client_key ~ '^[A-Za-z0-9_-]{8,64}$')
);
create unique index door_runs_open on public.door_runs (home_id) where ended_at is null and home_id is not null;

create table public.door_knocks (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.door_runs(id),
  address text not null check (length(address) between 3 and 300),
  addr_key text,
  result text not null check (result in ('talked', 'nobody', 'card', 'skip')),
  at timestamptz not null,
  met_key text check (met_key ~ '^[A-Za-z0-9_-]{8,64}$'),
  client_key text not null unique check (client_key ~ '^[A-Za-z0-9_-]{8,64}$'),
  created_at timestamptz not null default now()
);
create index door_knocks_run on public.door_knocks (run_id, address, at desc);
create index door_knocks_key on public.door_knocks (addr_key);

create trigger listing_sightings_no_change before update or delete on public.listing_sightings for each row execute function public.no_change();
create trigger door_knocks_no_change before update or delete on public.door_knocks for each row execute function public.no_change();
do $rls$
declare t text;
begin
  foreach t in array array['listing_settings', 'listing_alerts', 'listing_sightings', 'door_runs', 'door_knocks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $rls$;

-- ═══════════════ small ones (nobody may call them) ═══════════════
create function public.listing_lock() returns void language plpgsql security definer set search_path to 'public' as $$
begin
  for i in 1 .. 8 loop if pg_try_advisory_xact_lock(hashtext('public.listings')) then return; end if; perform pg_sleep(0.15); end loop;
  raise exception 'Busy, try again';
end $$;

create function public.listing_home_take(p_id uuid) returns public.for_sale_homes language plpgsql security definer set search_path to 'public' as $$
declare h public.for_sale_homes;
begin
  for i in 1 .. 8 loop
    begin select * into h from public.for_sale_homes where id = p_id for update nowait; return h;
    exception when lock_not_available then perform pg_sleep(0.15); end;
  end loop;
  raise exception 'Busy, try again';
end $$;

create function public.listing_followed(p_home uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.listing_sightings s left join public.listing_alerts a on a.id = s.alert_id where s.home_id = p_home and a.undone_at is null) $$;

-- an alert's home he has done nothing with: on no appraisal of his
create function public.listing_only_alert(h public.for_sale_homes) returns boolean language sql stable security definer set search_path to 'public' as $$
  select h.source = 'alert' and not exists (select 1 from public.appraisal_comps c where c.for_sale_id = h.id) $$;

-- a line of the email: plain characters, one space between words, never an address of a page or a person
create function public.listing_line(p jsonb, p_key text, p_max int) returns text language plpgsql immutable set search_path to 'public' as $$
declare v text;
begin
  if p->p_key is null or jsonb_typeof(p->p_key) = 'null' then return ''; end if;
  if jsonb_typeof(p->p_key) <> 'string' then raise exception '% must be words', initcap(p_key); end if;
  v := btrim(regexp_replace(regexp_replace(p->>p_key, '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g'));
  if length(v) > p_max then raise exception '% is too long', initcap(p_key); end if;
  if v ~* '(https?:|www\.|@|<|>)' or v ~* '\y[a-z0-9-]+\.(co\.nz|net\.nz|org\.nz|govt\.nz|ac\.nz|geek\.nz|maori\.nz|nz|com|net|org|info|biz|io|co|kiwi|homes|house|realestate|property|au|uk|app|me)\y(?!\.?\s*[0-9])' then raise exception '% has a link or an email address in it', initcap(p_key); end if;
  -- a phone number, however it is spaced: 0 or +64 and eight to eleven digits, or any seven in a row that aren't a price
  if v ~ '(^|[^0-9,.$])(\+|00)[ .()-]*6[ .()-]*4([ .()-]*[0-9]){7,}' or v ~ '(^|[^0-9,.$])\(?0([ .()-]*[0-9]){7,}' or (p_key <> 'price' and v ~ '[0-9]([ .()-]*[0-9]){6,}') then raise exception '% has a phone number in it', initcap(p_key); end if;
  return v;
end $$;

create function public.listing_count(p jsonb, p_key text, p_max int) returns numeric language plpgsql immutable set search_path to 'public' as $$
begin
  if p->p_key is null or jsonb_typeof(p->p_key) = 'null' then return null; end if;
  if p->>p_key !~ '^[0-9]{1,2}(\.5)?$' or (p->>p_key)::numeric > p_max then raise exception '% must be a number', initcap(p_key); end if;
  return (p->>p_key)::numeric;
end $$;

-- a figure only from an asking price: "$650,000", "Asking price $650,000". Anything else ("Enquiries over $650,000", "Deadline sale") is words
create function public.listing_price(p text) returns integer language sql immutable set search_path to 'public' as $$
  select case when v ~ '^\$? ?([0-9]{1,3}(,[0-9]{3})+|[0-9]{5,9})$' and length(regexp_replace(v, '\D', '', 'g')) between 5 and 9 then regexp_replace(v, '\D', '', 'g')::integer end
    from (select btrim(regexp_replace(lower(btrim(coalesce(p, ''))), '^(asking price|asking|fixed price|sale price|for sale|price)[ :-]*', '')) v) z $$;

-- the page of the advert, on the site's own host only, without what comes after the ? (it can say who was sent the email)
create function public.listing_link(p jsonb, p_site text) returns text language plpgsql immutable set search_path to 'public' as $$
declare v text := case when jsonb_typeof(p->'link') = 'string' then btrim(p->>'link') end;
begin
  if p->'link' is null or jsonb_typeof(p->'link') = 'null' or v = '' then return null; end if;
  if v is null or length(v) > 2000 or v !~ ('^https://(www\.)?' || case p_site when 'realestate' then 'realestate\.co\.nz' else 'trademe\.co\.nz' end || '/[!-~]*$') then raise exception 'The link must be the advert''s own page on that site'; end if;
  v := regexp_replace(v, '[?#].*$', '');
  if length(v) > 500 then raise exception 'The link is too long'; end if;
  return v;
end $$;

-- "40 Sample Street, Kenmure, Dunedin" and "Kenmure": the address without its suburb, and the suburb as the portal spells it
create function public.listing_place(p_address text, p_suburb text, out address text, out suburb text) language plpgsql immutable set search_path to 'public' as $$
declare s text[] := regexp_split_to_array(btrim(coalesce(p_address, ''), ' ,'), '\s*,\s*'); n int;
begin
  n := cardinality(s); suburb := public.report_suburb(regexp_replace(coalesce(p_suburb, ''), '\s*,\s*(dunedin( city)?|otago).*$', '', 'i'));
  while n > 1 and lower(s[n]) ~ '^((dunedin( city)?|new zealand|nz|otago|aotearoa)\s*)*([0-9]{4})?$' loop n := n - 1; end loop;
  if suburb = '' and n > 1 then suburb := public.report_suburb(s[n]); n := n - 1;
  elsif n > 1 and lower(public.report_suburb(s[n])) = lower(suburb) then n := n - 1; end if;
  address := array_to_string(s[1:n], ', ');
end $$;

-- ═══════════════ one listing, filed: the one engine (an email's, and the one Tim types) ═══════════════
-- What it does with a home that is here already:
--   on the market: the same home. Blanks are filled, and what an alert said before may be said again; a figure from anywhere else, or one he corrected, never changes.
--   offered for an appraisal, and not ticked: it stays offered, for that appraisal, with its own figures. Only the sighting is kept (so it shows on the listings pages).
--   the same home is the same number and street in the same suburb. The advert's link alone never joins two addresses, unless he corrected the one it was seen at. With no house
--     number to go by, the address, the suburb and the link must all agree. One he said is the same home as another (agent_listing_same) is that other.
--   he marked it withdrawn, or it sold: a new row only when this is a fresh listing since then: not an advert seen already, and not the other site's advert of
--     the listing that ended (said by: the other site had it in the two weeks before, and this one never did), nor one with no link within two weeks of "Came off". Otherwise the
--     sighting is kept and the home is not touched.
-- is it written as a place: a house number or a lot, and a street; or a road by its name? ("3 The Octagon" is; "Call me about this one" isn't)
create function public.listing_is_place(p text) returns boolean language plpgsql immutable set search_path to 'public' as $$
begin
  return (select case when d.toks <> '{}' then d.street <> '' and (d.typed or cardinality(d.pre) <= 3) when p ~* '^lot\s' then p ~* '^lot\s+[0-9]+[a-z]?\y.*[a-z]{2}' else d.typed and cardinality(d.pre) <= 5 and d.raw = '{}' end from public.door_read(p) d);
end $$;

-- is that row this home? By its key. With no house number the key is only the road, so the adverts tell them apart: two sections on one road with different links are two, and the
-- second is written "Sample Road (B)", as no two homes on the market may have one key (067)
create function public.listing_same(q public.for_sale_homes, p_key text, p_address text, p_suburb text, p_link text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select case when p_key ~ '^(lot ?)?[0-9]' then q.addr_key = p_key
    else lower(regexp_replace(q.address, ' \([B-Z]\)$', '')) = lower(p_address) and lower(q.suburb) = lower(p_suburb)
      and (p_link is null or not exists (select 1 from public.listing_sightings s where s.home_id = q.id and s.link is not null) or exists (select 1 from public.listing_sightings s where s.home_id = q.id and s.link = p_link)) end $$;

create function public.listing_put(p_home jsonb, p_site text, p_alert uuid, p_at timestamptz, out id uuid, out is_new boolean, out again boolean) language plpgsql security definer set search_path to 'public' as $$
declare a text; sb text; ag text; mt text; pw text; ht text; bd numeric; bt numeric; lk text; pr integer; k text; h public.for_sale_homes; hid uuid; d date := (p_at at time zone 'Pacific/Auckland')::date; x text;
  inc jsonb; upd jsonb := '{}'; f text; mark_at timestamptz; src text := case when p_site = 'hand' then 'tim' else 'alert' end; fs jsonb; got text;
begin
  is_new := false; again := false;
  if jsonb_typeof(p_home) is distinct from 'object' then raise exception 'It is not written as a home'; end if;
  select q into x from jsonb_object_keys(p_home) q where q not in ('address', 'suburb', 'agency', 'method', 'price', 'type', 'beds', 'baths', 'link') limit 1;
  if x is not null then raise exception 'Only the address, suburb, agency, method, price, type, beds, baths and link are kept. Leave out anything else'; end if;
  select q.address, q.suburb into a, sb from public.listing_place(public.listing_line(p_home, 'address', 120), public.listing_line(p_home, 'suburb', 60)) q;
  if length(a) < 3 or a !~ '[A-Za-z]' then raise exception 'It has no address'; end if;
  if not public.listing_is_place(a) then raise exception 'Its address is not a house number or lot and a street, or the name of a road'; end if;
  if sb = '' or sb !~ '[A-Za-z]' then raise exception 'It has no suburb'; end if;
  ag := public.listing_line(p_home, 'agency', 80); mt := public.listing_line(p_home, 'method', 100); pw := public.listing_line(p_home, 'price', 100); ht := public.listing_line(p_home, 'type', 60);
  bd := public.listing_count(p_home, 'beds', 50); bt := public.listing_count(p_home, 'baths', 50); if bd <> trunc(bd) then raise exception 'Beds must be a number'; end if;
  lk := case when p_site <> 'hand' then public.listing_link(p_home, p_site) end; pr := public.listing_price(pw);
  k := public.sales_addr_key(a, sb);

  -- the same address; before it, the same advert where he corrected the address it was seen at
  if lk is not null then select s.home_id into hid from public.listing_sightings s join public.for_sale_homes q on q.id = s.home_id where s.link = lk and q.status in ('offered', 'for_sale')
      and (q.field_sources->'address'->>'corrected' = 'true' or q.field_sources->'suburb'->>'corrected' = 'true') order by s.created_at desc limit 1; end if;
  if hid is null then select q.id into hid from public.for_sale_homes q where q.status in ('offered', 'for_sale') and public.listing_same(q, k, a, sb, lk) order by exists (select 1 from public.listing_sightings s where s.home_id = q.id and s.link = lk) desc, q.created_at, q.id limit 1; end if;
  -- one he said is the same home as another, under the next suburb's name
  if hid is null then select t.id into hid from public.for_sale_homes q join public.for_sale_homes t on t.id = public.diary_uuid(q.field_sources->'withdrawn'->>'same') and t.status in ('offered', 'for_sale')
      where q.status = 'withdrawn' and public.listing_same(q, k, a, sb, lk) order by q.created_at desc, q.id limit 1; end if;
  if hid is null then
    select q.* into h from public.for_sale_homes q where public.listing_same(q, k, a, sb, lk)
      and (q.status = 'sold' or (q.status = 'withdrawn' and coalesce(q.field_sources->'withdrawn'->>'why', '') <> 'removed')) order by q.created_at desc, q.id limit 1;
    if h.id is not null then
      mark_at := case when h.status = 'withdrawn' then coalesce((h.field_sources->'withdrawn'->>'at')::timestamptz, h.updated_at)
        else coalesce((select ((s.sold_on + 1)::timestamp at time zone 'Pacific/Auckland') from public.market_sales s where s.id = h.sale_id), h.sold_marked_at, h.updated_at) end;
      if p_at <= mark_at or (p_site <> 'hand' and lk is null and h.status = 'withdrawn' and p_at <= mark_at + interval '14 days') or (lk is not null and exists (select 1 from public.listing_sightings s where s.home_id = h.id and s.link = lk))
         or (p_site <> 'hand' and not exists (select 1 from public.listing_sightings s where s.home_id = h.id and s.site = p_site) and exists (select 1 from public.listing_sightings s where s.home_id = h.id and s.site <> p_site and s.seen_at between p_at - interval '14 days' and p_at)) then hid := h.id; end if;
    end if;
  end if;

  if hid is not null then
    if p_alert is not null and exists (select 1 from public.listing_sightings s where s.home_id = hid and s.alert_id = p_alert) then id := hid; again := true; return; end if;   -- twice in one email
    h := public.listing_home_take(hid);
    if h.status = 'for_sale' then
      inc := jsonb_strip_nulls(jsonb_build_object('method', nullif(mt, ''), 'price', pr, 'bedrooms', bd, 'bathrooms', bt, 'agency', nullif(ag, ''), 'listed_on', d)); fs := h.field_sources;
      for f in select q.key from jsonb_each(inc) q loop
        got := fs->f->>'source';
        if coalesce(fs->f->>'corrected', '') = 'true' or to_jsonb(h)->f = inc->f then continue; end if;
        if coalesce(to_jsonb(h)->>f, '') <> '' then
          if got is distinct from 'alert' or p_site = 'hand' then continue; end if;
          if f = 'listed_on' then if d >= h.listed_on then continue; end if;       -- the first day it was seen
          elsif (fs->f->>'at')::timestamptz > p_at then continue; end if;         -- an older email filed late
        end if;
        upd := upd || jsonb_build_object(f, inc->f); fs := fs || jsonb_build_object(f, jsonb_build_object('source', src, 'at', p_at));
      end loop;
      if upd <> '{}' then
        h := jsonb_populate_record(h, upd);
        update public.for_sale_homes q set method = h.method, price = h.price, bedrooms = h.bedrooms, bathrooms = h.bathrooms, agency = h.agency, listed_on = h.listed_on, field_sources = fs where q.id = hid;
      end if;
    end if;
  else
    if k !~ '^(lot ?)?[0-9]' and exists (select 1 from public.for_sale_homes q where q.status in ('offered', 'for_sale') and q.addr_key = k) then
      select a || ' (' || chr(g) || ')' into a from generate_series(66, 90) g where not exists (select 1 from public.for_sale_homes q where q.status in ('offered', 'for_sale') and q.addr_key = public.sales_addr_key(a || ' (' || chr(g) || ')', sb)) order by g limit 1;
      if a is null then raise exception 'There are too many on that road with no number'; end if;
    end if;
    fs := (select coalesce(jsonb_object_agg(q.key, jsonb_build_object('source', src, 'at', p_at)), '{}') from jsonb_each(jsonb_strip_nulls(jsonb_build_object('method', nullif(mt, ''), 'price', pr, 'bedrooms', bd, 'bathrooms', bt, 'agency', nullif(ag, ''), 'listed_on', d))) q);
    insert into public.for_sale_homes as q (address, suburb, status, method, price, listed_on, bedrooms, bathrooms, agency, source, source_url, gathered_at, field_sources)
      values (a, sb, 'for_sale', mt, pr, d, bd, bt, ag, src, lk, p_at, fs) returning q.id into hid;
    is_new := true;
  end if;
  insert into public.listing_sightings (home_id, alert_id, site, seen_at, method, price_words, home_type, link, made) values (hid, p_alert, p_site, p_at, mt, pw, ht, lk, is_new) on conflict do nothing;
  id := hid;
end $$;

-- ═══════════════ Claude's way in (add_listings, through claude_do and claude_add) ═══════════════
-- { site, email_id, received_at, said, homes: [ { address, suburb, agency, method, price, type, beds, baths, link } ] }: one email. A home that can't be kept is left out, told (its place in the list and why, never its
-- words) and counted; the rest are filed. None that can be: nothing is filed
create function public.claude_listings(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare s text := coalesce(p->>'site', ''); e text := btrim(coalesce(p->>'email_id', '')); t timestamptz; sd int; n int; i int := 0; c jsonb; aid uuid; o record; nw int := 0; kn int := 0; tw int := 0; bad jsonb := '[]'; nb int; miss int; f jsonb; w text; al public.listing_alerts;
begin
  if exists (select 1 from jsonb_object_keys(p) q where q not in ('site', 'email_id', 'received_at', 'said', 'homes')) then raise exception 'Only site, email_id, received_at, said and homes are taken'; end if;
  if s not in ('realestate', 'trademe') then raise exception 'Say which site the alert is from: realestate or trademe'; end if;
  if e !~ '^[!-~]{1,200}$' then raise exception 'Give the email''s own id'; end if;
  if coalesce(p->>'received_at', '') !~ '^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}(:?\d{2})?)$' then raise exception 'Give when the email came, as a date and time with its time zone'; end if;
  begin t := (p->>'received_at')::timestamptz; exception when others then raise exception 'That is not a real date and time'; end;
  if t > now() + interval '1 day' or t < now() - interval '400 days' then raise exception 'That email''s date is not right'; end if;
  if coalesce(p->>'said', '') <> '' then if p->>'said' !~ '^\d{1,3}$' then raise exception 'said is how many the subject says are new, as a number'; end if; sd := (p->>'said')::int; end if;
  if jsonb_typeof(p->'homes') is distinct from 'array' then raise exception 'homes must be a list'; end if;
  n := jsonb_array_length(p->'homes'); if n > 60 then raise exception 'At most 60 homes from one email'; end if;
  if n = 0 and coalesce(sd, 0) = 0 then raise exception 'There are no homes in it'; end if;
  perform public.listing_lock();
  select * into al from public.listing_alerts where site = s and email_id = e and undone_at is null;
  if al.id is not null then return jsonb_build_object('kind', 'listings', 'already', true, 'new', 0, 'known', al.listed - al.refused, 'missing', greatest(0, al.said - al.listed), 'unread', al.refused); end if;
  insert into public.listing_alerts (site, email_id, received_at, said, listed) values (s, e, t, sd, n) returning id into aid;
  for c in select q.value from jsonb_array_elements(p->'homes') q loop
    i := i + 1;
    begin select * into o from public.listing_put(c, s, aid, t);
      if o.is_new then nw := nw + 1; elsif o.again then tw := tw + 1; else kn := kn + 1; end if;
    exception when raise_exception then get stacked diagnostics w = message_text; if w like 'Busy%' then raise; end if; bad := bad || jsonb_build_object('n', i, 'why', w);
      when check_violation or numeric_value_out_of_range or invalid_text_representation then bad := bad || jsonb_build_object('n', i, 'why', 'One of its facts is outside what can be kept'); end;
  end loop;
  nb := jsonb_array_length(bad); if n > 0 and nb = n then raise exception 'None of its homes could be kept, so nothing was filed from this email. Home 1: %', bad->0->>'why'; end if;
  if nb > 0 then update public.listing_alerts set refused = nb where id = aid; end if;
  miss := greatest(0, sd - n);
  w := nw || case nw when 1 then ' new home' else ' new homes' end || ' from ' || case s when 'realestate' then 'realestate.co.nz' else 'Trade Me' end || ', ' || to_char(t at time zone 'Pacific/Auckland', 'FMDD FMMonth')
    || case when miss > 0 then '. ' || miss || ' more weren''t in the email' else '' end || case when nb > 0 then '. ' || nb || ' couldn''t be read' else '' end;
  f := public.claude_file('listings', 'in', w, '[]'::jsonb, jsonb_build_object('site', s, 'said', sd, 'new', nw, 'known', kn, 'twice', tw, 'missing', miss, 'unread', nb), jsonb_build_object('alert', aid), public.claude_print('listings|' || s || '|' || e));
  return jsonb_build_object('kind', 'listings', 'id', f->'id', 'new', nw, 'known', kn, 'twice', tw, 'missing', miss, 'unread', nb, 'refused', bad);
end $$;

-- taken back: of the homes that email named, those only alerts put on the list, no other email still names, and nobody has touched since (so whichever of two emails goes last takes the home). Nothing is deleted: a home goes off the list as one removed (067's words,
-- so no page shows it), and its email no longer counts
create function public.listing_alert_undo(p_alert uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare r record; h public.for_sale_homes; gone uuid[] := '{}'; kept int := 0;
begin
  perform public.listing_lock();
  update public.listing_alerts set undone_at = now() where id = p_alert and undone_at is null;
  for r in select s.home_id from public.listing_sightings s join public.for_sale_homes q on q.id = s.home_id where s.alert_id = p_alert and q.source = 'alert' and q.status in ('offered', 'for_sale') order by s.home_id loop
    h := public.listing_home_take(r.home_id);
    if h.status = 'for_sale' and h.source = 'alert' and h.checked_on is null and h.note = '' and h.photos = '[]' and h.tenure is null and h.listing_id is null and h.not_sale_ids = '{}'
       and not exists (select 1 from jsonb_each(h.field_sources) q where q.value->>'source' <> 'alert') and not public.listing_followed(h.id)
       and not exists (select 1 from public.appraisal_comps c where c.for_sale_id = h.id) and not exists (select 1 from public.door_runs d where d.home_id = h.id) then
      update public.for_sale_homes set status = 'withdrawn', field_sources = field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'claude', 'at', now(), 'why', 'removed')) where id = h.id;
      gone := gone || h.id;
    else kept := kept + 1; end if;
  end loop;
  return jsonb_build_object('gone', to_jsonb(gone), 'kept', kept);
end $$;

create function public.listing_alert_back(p_alert uuid, p_gone jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare i uuid; h public.for_sale_homes;
begin
  perform public.listing_lock();
  begin update public.listing_alerts set undone_at = null where id = p_alert;
  exception when unique_violation then raise exception 'That email was filed again since, so there is nothing to put back'; end;
  for i in select s.home_id from public.listing_sightings s where s.alert_id = p_alert order by 1 loop   -- whichever email's undo took it off
    h := public.listing_home_take(i);
    if h.status = 'withdrawn' and h.source = 'alert' and h.field_sources->'withdrawn'->>'source' = 'claude' and h.field_sources->'withdrawn'->>'why' = 'removed' and not exists (select 1 from public.for_sale_homes x where x.status in ('offered', 'for_sale') and x.addr_key = h.addr_key) then
      update public.for_sale_homes set status = 'for_sale', field_sources = field_sources - 'withdrawn' where id = i; end if;
  end loop;
end $$;

-- ═══════════════ the doors ═══════════════
-- an address read as doors: every number it covers with its letter (toks: "14 to 16" is 14, 15 and 16; "14A & B" is 14a and 14b; "2/14 - 16" is 14 to 16; a flat is its building's
-- door), and its street with no spaces, hyphens or apostrophes, short words as sales_addr_key has them and a few more only people write (pre: that street built up a word at a time, so
-- "sample st kenmure" begins with "sample st"; main: its main word). clean: nothing in it is left unread. typed: it has a word like Street. raw, flat: every number and every letter in
-- it, for an address that can't be read cleanly. src/doors-core.js reads the same way: tests/door-spellings.json holds both to it.
create function public.door_read(p text, out toks text[], out street text, out pre text[], out main text, out clean boolean, out typed boolean, out raw int[], out flat text) language plpgsql immutable set search_path to 'public' as $$
declare s text; u text; rest text; done text := ''; m text[]; e text[]; lst text; bef text; aft text; bt boolean; at_ boolean; t text[]; n int; prev int; pl text; rng boolean := false; i int; x text; c text; got int := 0; odd boolean := false;
  canon constant jsonb := '{"street":"st","str":"st","strt":"st","saint":"st","road":"rd","avenue":"ave","av":"ave","aven":"ave","avenu":"ave","crescent":"cres","cr":"cres","cresc":"cres","crs":"cres","place":"pl","plc":"pl","terrace":"tce","ter":"tce","terr":"tce","terace":"tce","drive":"dr","drv":"dr","dve":"dr","lane":"ln","la":"ln","highway":"hwy","hway":"hwy","hiway":"hwy","highwy":"hwy","court":"ct","crt":"ct","grove":"gr","grv":"gr","parade":"pde","square":"sq","close":"cl","esplanade":"esp","esplande":"esp","boulevard":"blvd","mount":"mt","heights":"hts","track":"trk"}';
  kinds constant text[] := array['st', 'rd', 'ave', 'cres', 'pl', 'tce', 'dr', 'ln', 'hwy', 'ct', 'gr', 'pde', 'sq', 'cl', 'esp', 'blvd', 'hts', 'trk', 'rise', 'way', 'row', 'walk', 'mews', 'quay', 'loop', 'crest', 'octagon', 'mall', 'steps', 'path'];
  one constant text := '[0-9]{1,6}[a-z]?';
  lst_re text := '\y' || one || '(?:(?:\s*[-&+,;/]\s*|\s+(?:to|and|or|through|thru|till|til|until)\s+|\s+)' || one || '\y|(?:\s*[-&+,]\s*|\s+(?:to|and|or)\s+)[a-z]\y)*\y';
  units constant text := '\y(?:flats?|units?|apartments?|apts?|villas?|suites?|shops?|levels?|lvl|floors?|studio|townhouse|block)\.?\s*';
begin
  toks := '{}'; street := ''; pre := '{}'; main := ''; typed := false;
  s := translate(lower(coalesce(p, '')), 'āēīōū–—‑‐−’‘''`´#', 'aeiou-----'); s := btrim(regexp_replace(replace(s, '½', ' 1/2'), '\s+', ' ', 'g'), ' ,.');
  flat := regexp_replace(s, '[^a-z0-9]', '', 'g'); raw := array(select distinct q[1]::int from regexp_matches(s, '(?<![0-9])([0-9]{1,6})(?![0-9])', 'g') q);
  u := regexp_replace(s, '(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)', '', 'g'); if u ~ '[0-9]' then s := u; end if;   -- a rural delivery number
  s := regexp_replace(s, '\ybetween\s+(' || one || ')\s+(?:and|&)\s+', '\1 to ', 'g');
  if s ~ '^[0-9]+\s+[13]/[24]\s' then s := regexp_replace(s, '^([0-9]+)\s+[13]/[24]\s', '\1 '); elsif s ~ '[0-9]\s+[13]/[24]\y' then odd := true; end if;   -- "14 1/2"
  u := regexp_replace(s, units || '(?:' || one || '|[a-z])\y\s*[,/-]?\s*', ' ', 'g'); s := case when u ~ '[0-9]' then u else regexp_replace(s, units || '(?=[0-9])', '', 'g') end;
  s := regexp_replace(s, '\y(?:no|nos|num|number|numbers|house)\y\.?\s*(?=[0-9])', '', 'g');
  s := regexp_replace(s, '\y' || one || '\s*-\s*' || one || '/(?=[0-9])', '', 'g');   -- flats 1-3/14
  s := regexp_replace(s, '\y(' || one || ')/(' || one || ')/(?=[0-9])', '\1, \2, ', 'g');
  s := regexp_replace(s, '\y(?:' || one || '|[a-z])/(?=[0-9])', '', 'g');
  s := regexp_replace(s, '\y([0-9]+)\s+([a-z])\s+(?=[a-z]+\.?\s+[a-z])', '\1\2 ', 'g');
  s := btrim(regexp_replace(s, '\s+', ' ', 'g'), ' ,.');
  -- each group of numbers in turn: the first with a street after it; else with one before it ("Sample Street 14"); else with any words after it
  for i in 1 .. 3 loop
    rest := s; done := '';
    loop
      m := regexp_match(rest, '^(.*?)(' || lst_re || ')(.*)$'); exit when m is null;
      bef := btrim(regexp_replace(done || m[1], '^.*[,;]\s*(?=[^,;]*[a-z])', ''), ' ,.;'); aft := btrim(split_part(btrim(m[3], ' ,.;'), ',', 1));
      if aft !~ '^[a-z]' or m[3] ~ '^[a-z0-9]' then aft := ''; end if;
      t := regexp_split_to_array(aft, '[^a-z0-9]+'); at_ := exists (select 1 from unnest(t) with ordinality q(w, o) where coalesce(canon->>q.w, q.w) = any (kinds) and (q.o > 1 or (q.w !~ '^(st|saint)$' and cardinality(t) = 1)));
      t := regexp_split_to_array(bef, '[^a-z0-9]+'); bt := cardinality(t) > 1 and coalesce(canon->>t[cardinality(t)], t[cardinality(t)]) = any (kinds) and bef !~ '[0-9]';
      if (i = 1 and at_) or (i = 2 and bt) or (i = 3 and aft <> '') then got := i; exit; end if;
      done := done || m[1] || ' ' ; rest := m[3];
    end loop;
    exit when got > 0;
  end loop;
  clean := not odd;
  if got > 0 then
    street := case when got = 2 then bef else aft end; lst := m[2]; typed := got < 3;
    if got <> 2 and bt or got = 2 and aft <> '' and m[3] !~ '^\s*,' then clean := false; end if;   -- "Sample Court, 14 Example": which is the street?
    u := regexp_replace(done || m[1] || ' ' || m[3], '\y9[0-9]{3}\y', '', 'g'); if u ~ '[0-9]' or u ~ '\y(cnr|corner|opposite|opp|behind|near|beside|between|next)\y' then clean := false; end if;
    prev := null; pl := '';
    for e in select q from regexp_matches(lst, '([0-9]{1,6})([a-z]?)|\y([a-z])\y|(-|\yto\y|through|thru|till|til|until)', 'g') q loop
      if e[4] is not null then rng := true; continue; end if;
      if e[3] is not null then
        if rng and e[3] > pl and pl <> '' then toks := toks || array(select prev || chr(g) from generate_series(ascii(pl) + 1, ascii(e[3])) g); else toks := toks || (prev || e[3]); end if; pl := e[3];
      else n := e[1]::int;
        if rng and prev is not null and n > prev and n - prev <= 100 then toks := toks || array(select g::text from generate_series(prev + 1, n - 1) g);
        elsif rng and n = prev and e[2] > pl and pl <> '' then toks := toks || array(select prev || chr(g) from generate_series(ascii(pl) + 1, ascii(e[2]) - 1) g); end if;
        toks := toks || (n || e[2]); prev := n; pl := e[2];
      end if; rng := false;
    end loop;
    toks := array(select q.t from unnest(toks) with ordinality q(t, o) group by q.t order by min(q.o));
  else
    clean := false; if s !~ '[0-9]' then street := split_part(s, ',', 1); t := regexp_split_to_array(street, '[^a-z0-9]+'); typed := cardinality(t) > 1 and coalesce(canon->>t[cardinality(t)], t[cardinality(t)]) = any (kinds); end if;
  end if;
  x := ''; t := array(select q from regexp_split_to_table(street, '[^a-z0-9]+') q where q <> '');
  foreach c in array t loop x := x || coalesce(canon->>c, c); pre := pre || x; end loop; street := x;
  main := coalesce((select q from unnest(t) q where not coalesce(canon->>q, q) = any (kinds || array['the', 'upper', 'lower', 'north', 'south', 'east', 'west', 'old', 'new', 'mt']) order by length(q) desc, q limit 1), left((select q from unnest(t) q order by length(q) desc, q limit 1), 3), '');
end $$;

-- is this mark's address this door? The street the same, or one the start of the other ("sample st" and "sample st kenmure", a suburb with no comma), and a number of its own. A letter
-- that is a door of its own here (36A beside 36) is only that door; one that isn't is the number's
create function public.door_fits(m_toks text[], m_street text, m_pre text[], d_toks text[], d_street text, d_pre text[], p_all text[]) returns boolean language sql immutable set search_path to 'public' as $$
  select m_street <> '' and d_street <> '' and (m_street = any (d_pre) or d_street = any (m_pre))
    and exists (select 1 from unnest(m_toks) a(t), unnest(d_toks) b(t) where a.t = b.t or (rtrim(a.t, 'abcdefghijklmnopqrstuvwxyz') = rtrim(b.t, 'abcdefghijklmnopqrstuvwxyz') and not a.t = any (p_all))) $$;

-- the numbers an address has in it, and '-' when two of them could be a run ("14 to 16" is 15 too): what tells whether it is worth reading for a door
create function public.door_numbers(p text) returns text[] language sql immutable set search_path to 'public' as $$
  select string_to_array(btrim(regexp_replace(coalesce(p, ''), '[^0-9]+', ' ', 'g')), ' ') || case when p ~* '[0-9][a-z]?\s*([-–—‑‐−]|to|and|&|through|thru|till?|until)\s*([0-9]+[a-z]?/)?[0-9]' then array['-'] else '{}' end $$;

-- and one that can't be read cleanly, or has no word like Street: is that number in it, and the street's main word?
create function public.door_might(m_raw int[], m_flat text, d_toks text[], d_main text) returns boolean language sql immutable set search_path to 'public' as $$
  select d_main <> '' and position(d_main in m_flat) > 0 and m_raw && array(select rtrim(q, 'abcdefghijklmnopqrstuvwxyz')::int from unnest(d_toks) q) $$;

-- may this person's door be knocked? No, when any record that is them is marked, has died, is LockedOn's mark or a question about it, or has a stop on them
create function public.door_person_no(p_contact uuid) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare k uuid := coalesce(public.person_kept(p_contact), p_contact); c public.crm_contacts;
begin
  for c in select x.* from public.crm_contacts x where x.id = any (public.outreach_person_all(k) || p_contact) loop
    if c.status in ('do_not_contact', 'deceased') or coalesce((public.lockedon_on(c.id)).state, '') in ('matched', 'check') or exists (select 1 from public.outreach_stops s where s.contact_id = c.id and s.lifted_at is null) then return true; end if;
    if c.archived_at is null and not coalesce((public.person_reach_do(c.id)->>'ok')::boolean, false) then return true; end if;
  end loop;
  return false;
end $$;

-- the doors asked about, in that order: { a, out } for one to leave out; else { a, listed, know: [ { what, on, name, id, result } ] }, what: met | letter | flyer | lead |
-- person | knocked. listed: that home is on the market now (whoever with), so it is no door to knock
create function public.door_marks(p_doors text[], p_suburb text, p_know boolean default true) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare res jsonb := '[]'; sb text := public.sales_suburb_norm(p_suburb); hits jsonb; mk jsonb; r record; ids uuid[]; ppl uuid[]; rows_ uuid[]; nm text[]; is_out boolean; kn jsonb; fine bigint[];
begin
  if p_doors is null or cardinality(p_doors) = 0 then return res; end if;
  if cardinality(p_doors) > 2000 then raise exception 'Too many doors at once'; end if;
  -- every address the portal holds that could be one of these doors, and which door it is. Only an address with a door's main word in it is read. sure: it is that door, not only
  -- one it might be. A home joined with another (properties.replaced_by) is every address of the two
  with d0 as materialized (select u.o, u.a, d.*, coalesce(nullif(sb, ''), public.sales_suburb_norm(public.appraisal_addr_parts(u.a)->>'suburb')) as sub from unnest(p_doors) with ordinality u(a, o), public.door_read(u.a) d),
    door as materialized (select x.*, array(select q.t from d0 y, unnest(y.toks) q(t) where y.street = x.street) as al, public.door_numbers(array_to_string(x.toks, ' ')) || '-'::text as nos from d0 x where x.toks <> '{}' and x.street <> ''),
    near as materialized (select p.id, p.address as a, p.replaced_by from (select q.*, regexp_replace(translate(lower(q.address), 'āēīōū', 'aeiou'), '[^a-z0-9]', '', 'g') z, public.door_numbers(q.address) ns from public.properties q offset 0) p where exists (select 1 from door where position(door.main in p.z) > 0 and p.ns && door.nos)),
    home as materialized (select door.o, n.id, n.replaced_by, f.sure, n.a, door.sub from near n cross join lateral public.door_read(n.a) w join door on true cross join lateral (select (w.street = any (door.pre) or door.street = any (w.pre)) and public.door_fits(w.toks, w.street, w.pre, door.toks, door.street, door.pre, door.al) as sure) f
      where f.sure or (not (w.clean and w.typed) and public.door_might(w.raw, w.flat, door.toks, door.main))),
    kin as materialized (select distinct h.o, p.id, p.address as a, h.sub from home h join public.properties p on p.id <> h.id and (p.id = h.replaced_by or p.replaced_by = h.id or p.replaced_by = h.replaced_by) where h.sure),
    every as materialized (select door.o, door.toks, door.street, door.pre, door.main, door.al, door.sub, door.nos from door union all select kin.o, w.toks, w.street, w.pre, w.main, w.toks, kin.sub, public.door_numbers(array_to_string(w.toks, ' ')) || '-'::text from kin, public.door_read(kin.a) w where w.toks <> '{}' and w.street <> ''),
    place as materialized (select q.*, regexp_replace(translate(lower(q.a), 'āēīōū', 'aeiou'), '[^a-z0-9]', '', 'g') z, public.door_numbers(q.a) ns from (
      select 'stop' as what, s.id, case when btrim(s.address) <> '' then s.address else replace(coalesce(s.addr_key, ''), '|', ', ') end a, '' as s from public.outreach_stops s where s.lifted_at is null
      union all select 'stop', s.id, replace(s.addr_key, '|', ', '), '' from public.outreach_stops s where s.lifted_at is null and btrim(s.address) <> '' and btrim(coalesce(s.addr_key, '')) <> ''
      union all select 'row', w.id, w.address, w.suburb from public.outreach_rows w
      union all select 'sale', h.id, h.address, h.suburb from public.for_sale_homes h where h.status in ('offered', 'for_sale')
      union all select 'met', m.id, m.met->>'place', '' from public.crm_communications m where m.met->>'place' <> '' and m.removed_at is null
      union all select case when q.state = 'check' and q.fields->>'dnc' = 'true' then 'wait' else 'lo' end, q.id, q.fields->>'address', '' from public.lockedon_records q where btrim(coalesce(q.fields->>'address', '')) <> '' and ((q.state = 'check' and q.fields->>'dnc' = 'true') or q.contact_id is not null)
      union all select 'knock', k.id, k.address, g.suburb from public.door_knocks k join public.door_runs g on g.id = k.run_id) q),
    seen as materialized (select pl.what, pl.id, pl.a, pl.s, w.* from place pl cross join lateral public.door_read(pl.a) w where exists (select 1 from every e where position(e.main in pl.z) > 0 and pl.ns && e.nos)),
    hit as (select e.o, n.what, n.id, n.a, n.s, e.sub, f.sure from seen n join every e on true cross join lateral (select (n.street = any (e.pre) or e.street = any (n.pre)) and public.door_fits(n.toks, n.street, n.pre, e.toks, e.street, e.pre, e.al) as sure) f
        where f.sure or (not (n.clean and n.typed) and public.door_might(n.raw, n.flat, e.toks, e.main))
      union all select home.o, 'home', home.id, home.a, '', home.sub, home.sure from home union all select kin.o, 'home', kin.id, kin.a, '', kin.sub, true from kin)
  select coalesce(jsonb_agg(jsonb_build_object('o', hit.o, 'what', hit.what, 'id', hit.id, 'here', hit.sure and (z.s = '' or hit.sub = '' or z.s = hit.sub))), '[]'), (select coalesce(array_agg(d0.o), '{}') from d0 where d0.clean and d0.toks <> '{}' and d0.street <> '') into hits, fine
    from (select distinct * from hit) hit cross join lateral (select public.sales_suburb_norm(coalesce(nullif(hit.s, ''), public.appraisal_addr_parts(hit.a)->>'suburb')) s) z;
  hits := coalesce(hits, '[]');
  -- whose name is marked, wherever they live: each stop's, anybody marked who no sweep has put a stop on yet, and LockedOn's marked rows still waiting
  select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'f', to_jsonb(q.f))), '[]') into mk from (
    select s.id, s.folds f from public.outreach_stops s where s.lifted_at is null
    union all select null, public.outreach_folds(public.outreach_person_names(array[c.id])) from public.crm_contacts c where c.status in ('do_not_contact', 'deceased') or c.id::text in (select q.lockedon_id from public.lockedon_records q where q.kind = 'mark' and q.state in ('matched', 'check'))
    union all select null, public.outreach_folds(public.outreach_people(q.fields->'name')) from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and btrim(coalesce(q.fields->>'name', '')) <> '') q where cardinality(q.f) > 0;
  for r in select u.a, u.o from unnest(p_doors) with ordinality u(a, o) order by u.o loop
    ids := array(select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'home');
    rows_ := array(select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'row');
    if not r.o = any (fine) then res := res || jsonb_build_object('a', r.a, 'out', true); continue; end if;   -- its own number or street can't be read for certain
    is_out := exists (select 1 from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' in ('stop', 'wait'))
      or exists (select 1 from public.outreach_rows w, jsonb_array_elements(w.flags) f where w.id = any (rows_) and f->>'code' in ('stop', 'maybe', 'died') and not coalesce((f->>'ok')::boolean, false))
      or exists (select 1 from public.lockedon_records q where q.property_id = any (ids) and q.state = 'check' and q.fields->>'dnc' = 'true');
    -- everybody tied to that home: who owns or lives there, its file's people, its leads' people, whoever he met there, whoever a letter there was settled on
    ppl := array(select distinct z.c from (
        select x.contact_id c from public.crm_property_links x where x.property_id = any (ids) and x.is_current and x.role not in ('enquirer', 'open_home_attendee', 'viewing', 'prospective_buyer', 'solicitor', 'broker', 'referrer')
        union all select x.contact_id from public.property_people x where x.property_id = any (ids) and x.role is distinct from 'former'
        union all select x.contact_id from public.leads x where x.property_id = any (ids)
        union all select x.contact_id from public.lead_people x join public.leads l on l.id = x.lead_id where l.property_id = any (ids)
        union all select x.contact_id from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where m.met is not null and m.removed_at is null and (x.property_id = any (ids) or m.id in (select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'met'))
        union all select x.contact_id from public.lockedon_records x where x.property_id = any (ids)
        union all select x.contact_id from public.lockedon_records x where x.id in (select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'lo')
        union all select x.contact_id from public.outreach_rows x where x.id = any (rows_)) z where z.c is not null);
    is_out := is_out or exists (select 1 from unnest(ppl) q(c) where public.door_person_no(q.c));
    if not is_out and mk <> '[]' then
      nm := public.outreach_folds(public.outreach_people(to_jsonb(array(select x.legal_name from public.property_people x where x.property_id = any (ids) and x.role is distinct from 'former' and btrim(x.legal_name) <> '') || array(select x.owners_on_title from public.properties x where x.id = any (ids) and btrim(coalesce(x.owners_on_title, '')) <> ''))));
      if cardinality(ppl) > 0 then nm := nm || public.outreach_folds(array(select n.t from unnest(ppl) q(c), unnest(public.outreach_person_names(array[q.c])) n(t))); end if;
      is_out := nm <> '{}' and exists (select 1 from jsonb_array_elements(mk) s, lateral (select array(select jsonb_array_elements_text(s->'f')) f) z where public.outreach_stop_level(z.f, null, nm, public.outreach_words(array_to_string(nm, ' '), nm), null) > 0)
        -- a name on a letter there, unless he said "Different person" about that very stop
        or exists (select 1 from public.outreach_rows w, jsonb_array_elements(mk) s, lateral (select array(select jsonb_array_elements_text(s->'f')) f) z where w.id = any (rows_)
          and not exists (select 1 from jsonb_array_elements(w.flags) fl where fl->>'stop' = s->>'id' and coalesce((fl->>'ok')::boolean, false)) and public.outreach_stop_level(z.f, null, w.folds, w.name_words, null) > 0);
    end if;
    if is_out then res := res || jsonb_build_object('a', r.a, 'out', true); continue; end if;
    if not p_know then res := res || jsonb_build_object('a', r.a, 'out', false); continue; end if;
    -- what he knows already, in the same suburb: the newest of each
    ids := array(select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'home' and (q->>'here')::boolean);
    select coalesce(jsonb_agg(z.j order by z.n, z.d desc nulls last), '[]') into kn from (
      (select 1 n, m.occurred_at d, jsonb_build_object('what', 'met', 'on', (m.occurred_at at time zone 'Pacific/Auckland')::date, 'name', public.claude_a_name(public.person_shown(x.contact_id)), 'id', x.contact_id) j from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id
        where m.met is not null and m.removed_at is null and m.direction <> 'internal' and x.contact_id is not null and (x.property_id = any (ids) or m.id in (select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'met' and (q->>'here')::boolean)) order by m.occurred_at desc limit 2)
      union all (select 2, l.created_at, jsonb_build_object('what', 'lead', 'name', public.claude_a_name(public.person_shown(l.contact_id)), 'id', l.id) from public.leads l where l.property_id = any (ids) and l.status = 'open' order by l.created_at desc limit 1)
      union all (select 3, null, jsonb_build_object('what', 'person', 'name', public.claude_a_name(public.person_shown(x.contact_id)), 'id', x.contact_id) from public.crm_property_links x join public.crm_contacts c on c.id = x.contact_id and c.archived_at is null where x.property_id = any (ids) and x.is_current and x.role in ('owner', 'occupier', 'tenant', 'vendor')
        and not exists (select 1 from public.leads l where l.property_id = any (ids) and l.status = 'open' and l.contact_id = x.contact_id)
        and not exists (select 1 from public.crm_communications m join public.crm_communication_links y on y.communication_id = m.id where m.met is not null and m.removed_at is null and y.property_id = any (ids) and y.contact_id = x.contact_id) order by x.created_at desc limit 1)
      union all (select 4, w.delivered_on, jsonb_build_object('what', b.kind, 'on', w.delivered_on) from public.outreach_rows w join public.outreach_batches b on b.id = w.batch_id where w.id in (select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'row' and (q->>'here')::boolean) and w.delivered_on is not null order by w.delivered_on desc limit 1)
      union all (select 5, k.at, jsonb_build_object('what', 'knocked', 'result', k.result, 'on', (k.at at time zone 'Pacific/Auckland')::date) from public.door_knocks k where k.result <> 'skip' and k.id in (select (q->>'id')::uuid from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'knock' and (q->>'here')::boolean) order by k.at desc limit 1)) z;
    res := res || jsonb_build_object('a', r.a, 'out', false, 'listed', exists (select 1 from jsonb_array_elements(hits) q where (q->>'o')::int = r.o and q->>'what' = 'sale'), 'know', kn);
  end loop;
  return res;
end $$;

-- ═══════════════ Tim's own (is_agent() first) ═══════════════
create function public.listing_json(h public.for_sale_homes) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; st public.listing_settings;
begin
  select * into st from public.listing_settings;
  return (select jsonb_build_object('id', h.id, 'address', h.address, 'suburb', h.suburb, 'status', h.status, 'method', h.method, 'price', h.price, 'agency', h.agency, 'bedrooms', h.bedrooms, 'bathrooms', h.bathrooms, 'listed_on', coalesce(h.listed_on, case when h.status = 'offered' then (min(s.seen_at) at time zone 'Pacific/Auckland')::date end),
      'days', case when h.status in ('offered', 'for_sale') then greatest(0, td - coalesce(h.listed_on, case when h.status = 'offered' then (min(s.seen_at) at time zone 'Pacific/Auckland')::date end)) end, 'checked_on', h.checked_on, 'mine', exists (select 1 from unnest(st.suburbs) x where lower(x) = lower(h.suburb)),
      'fresh', h.status in ('offered', 'for_sale') and min(s.created_at) > st.looked_at, 'first_at', min(s.created_at), 'price_words', (array_agg(s.price_words order by s.seen_at desc, s.id) filter (where s.price_words <> ''))[1], 'home_type', (array_agg(s.home_type order by s.seen_at desc, s.id) filter (where s.home_type <> ''))[1],
      'off_on', case when h.status = 'withdrawn' then ((h.field_sources->'withdrawn'->>'at')::timestamptz at time zone 'Pacific/Auckland')::date end,
      'sites', (select coalesce(jsonb_agg(jsonb_build_object('site', z.site, 'link', z.link, 'on', z.d) order by z.site), '[]') from (select distinct on (q.site) q.site, q.link, (q.seen_at at time zone 'Pacific/Auckland')::date d from public.listing_sightings q left join public.listing_alerts a on a.id = q.alert_id where (q.home_id = h.id or q.home_id in (select t.id from public.for_sale_homes t where t.status = 'withdrawn' and t.field_sources->'withdrawn'->>'same' = h.id::text)) and a.undone_at is null order by q.site, q.link is null, q.seen_at desc, q.id) z))
    from public.listing_sightings s left join public.listing_alerts a on a.id = s.alert_id where s.home_id = h.id and a.undone_at is null);
end $$;

-- the alerts that were cut short, or had a home that couldn't be read, since a time. listed: how many are here. missing: how many aren't. unread: of those, in the email but not readable
create function public.listing_short(p_since timestamptz) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('site', a.site, 'on', (a.received_at at time zone 'Pacific/Auckland')::date, 'said', a.said, 'listed', a.listed - a.refused, 'missing', greatest(0, coalesce(a.said, 0) - a.listed) + a.refused, 'unread', a.refused) order by a.received_at desc), '[]')
    from public.listing_alerts a where a.undone_at is null and (a.said > a.listed or a.refused > 0) and a.created_at > p_since $$;

-- Haven't sold: on the market 84 days and over, and what he said came off. ask: nobody has said for 84 days if it is still for sale
create function public.listing_unsold() returns table (id uuid, ask boolean, off boolean) language sql stable security definer set search_path to 'public' as $$
  with td as (select (now() at time zone 'Pacific/Auckland')::date d)
  select h.id, h.status <> 'withdrawn' and td.d - greatest(h.listed_on, h.checked_on) >= 84, h.status = 'withdrawn' from public.for_sale_homes h, td
   where public.listing_followed(h.id) and ((h.status in ('offered', 'for_sale') and td.d - h.listed_on >= 84)
     or (h.status = 'withdrawn' and h.field_sources->'withdrawn'->>'source' = 'tim' and coalesce(h.field_sources->'withdrawn'->>'why', '') <> 'removed' and coalesce((h.field_sources->'withdrawn'->>'not_now')::date, '-infinity') < td.d - 30
       and not exists (select 1 from public.for_sale_homes x where x.id <> h.id and x.status in ('offered', 'for_sale', 'sold') and x.addr_key = h.addr_key and x.created_at > h.created_at))) $$;

-- of the homes that came off, the ones the door rules leave out: all of them asked about at once
create function public.listing_out(p_ids uuid[]) returns uuid[] language sql stable security definer set search_path to 'public' as $$
  with h as (select q.id, q.address, q.suburb, row_number() over (order by q.id) o from public.for_sale_homes q where q.id = any (p_ids))
  select coalesce(array_agg(h.id), '{}') from h join jsonb_array_elements(public.door_marks(array(select z.address || ', ' || z.suburb from h z order by z.o), null, false)) with ordinality m(v, o) on m.o = h.o where (m.v->>'out')::boolean is distinct from false $$;

create function public.agent_listings_home() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare st public.listing_settings; n jsonb; m int; o int; off uuid[]; asks int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into st from public.listing_settings;
  with f as (select h.id, h.address, exists (select 1 from unnest(st.suburbs) x where lower(x) = lower(h.suburb)) mine, min(s.created_at) c from public.for_sale_homes h join public.listing_sightings s on s.home_id = h.id left join public.listing_alerts a on a.id = s.alert_id
      where h.status in ('offered', 'for_sale') and a.undone_at is null group by h.id having min(s.created_at) > st.looked_at),
    t as (select f.*, row_number() over (order by f.c desc, f.address collate "C", f.id) i from f where f.mine)
  select (select coalesce(jsonb_agg(public.listing_json(h) order by t.i), '[]') from t join public.for_sale_homes h on h.id = t.id where t.i <= 5), (select count(*) from f), (select count(*) from f where f.mine) into n, m, o;
  select coalesce(array_agg(u.id) filter (where u.off), '{}'), count(*) filter (where u.ask) into off, asks from public.listing_unsold() u;
  return jsonb_build_object('mine', n, 'mine_n', o, 'rest_n', m - o, 'short', public.listing_short(st.looked_at), 'unsold', jsonb_build_object('ask', asks, 'off', cardinality(off) - cardinality(public.listing_out(off))),
    'run', (select jsonb_build_object('id', d.id, 'address', h.address, 'started_at', d.started_at) from public.door_runs d left join public.for_sale_homes h on h.id = d.home_id where d.ended_at is null order by d.started_at desc limit 1),
    'open', (select coalesce(jsonb_agg(d.id), '[]') from public.door_runs d where d.ended_at is null));   -- every run not ended: a phone holding any other lets it go
end $$;

-- { tab: new | market | unsold, suburb, agency, mine, page }: 50 a page
create function public.agent_listings(p jsonb default '{}') returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare tb text := coalesce(nullif(p->>'tab', ''), 'new'); sb text := lower(public.report_suburb(p->>'suburb')); ag text := lower(btrim(coalesce(p->>'agency', ''))); mn boolean := coalesce(p->>'mine' = 'true', false); pg int := case when p->>'page' ~ '^\d{1,4}$' then (p->>'page')::int else 0 end; st public.listing_settings; ids uuid[]; r jsonb; no uuid[] := '{}';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if tb not in ('new', 'market', 'unsold') then raise exception 'Choose New, On the market or Haven''t sold'; end if;
  select * into st from public.listing_settings;
  with u as (select * from public.listing_unsold() where tb = 'unsold'), f as (
      select h.id, h.address, h.suburb, btrim(h.agency) agency, h.listed_on, exists (select 1 from unnest(st.suburbs) x where lower(x) = lower(h.suburb)) mine, min(s.created_at) c from public.for_sale_homes h join public.listing_sightings s on s.home_id = h.id left join public.listing_alerts a on a.id = s.alert_id
       where a.undone_at is null and case when tb = 'unsold' then h.id in (select u.id from u) else h.status in ('offered', 'for_sale') end group by h.id having tb <> 'new' or min(s.created_at) > least(st.looked_at, now() - interval '14 days')),
    g as (select f.*, (not mn or f.mine) and (sb = '' or lower(f.suburb) = sb) and (ag = '' or lower(f.agency) = ag) hit from f),
    t as (select g.id, row_number() over (order by case when tb = 'new' then not g.mine else false end, case when tb = 'new' then g.c end desc nulls last, case when tb = 'market' then g.listed_on end desc nulls last, case when tb = 'unsold' then (select u.off from u where u.id = g.id) end desc nulls last, case when tb = 'unsold' then g.listed_on end nulls last, g.address collate "C", g.id) i from g where g.hit)
  select (select array_agg(t.id order by t.i) from t where t.i > pg * 50 and t.i <= pg * 50 + 50), jsonb_build_object('total', (select count(*) from t),
      'suburbs', (select coalesce(jsonb_agg(jsonb_build_object('name', z.suburb, 'n', z.n, 'mine', z.mine) order by not z.mine, z.suburb), '[]') from (select g.suburb, count(*) n, bool_or(g.mine) mine from g where g.suburb <> '' group by g.suburb) z),
      'agencies', (select coalesce(jsonb_agg(jsonb_build_object('name', z.a, 'n', z.n) order by z.n desc, z.a), '[]') from (select min(g.agency) a, count(*) n from g where g.agency <> '' and (not mn or g.mine) and (sb = '' or lower(g.suburb) = sb) group by lower(g.agency)) z)) into ids, r;
  if tb = 'unsold' then no := public.listing_out(array(select q.id from public.for_sale_homes q where q.id = any (ids) and q.status = 'withdrawn')); end if;
  return r || jsonb_build_object('tab', tb, 'page', pg, 'size', 50, 'mine_suburbs', to_jsonb(st.suburbs), 'short', case when tb = 'new' then public.listing_short(least(st.looked_at, now() - interval '7 days')) else '[]' end,
    'rows', (select coalesce(jsonb_agg(public.listing_json(h) || case when tb = 'unsold' then (select jsonb_build_object('ask', u.ask, 'off', u.off) from public.listing_unsold() u where u.id = h.id)
        -- one that came off: what the door rules say of it, so he is never pointed at somebody who asked to be left alone
        || case when h.status = 'withdrawn' then jsonb_build_object('out', h.id = any (no)) else '{}' end else '{}' end order by q.o), '[]')
      from unnest(ids) with ordinality q(i, o) join public.for_sale_homes h on h.id = q.i));
end $$;

-- he has looked: what came on before now is no longer new
create function public.agent_listings_looked() returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.listing_settings set looked_at = now() where id;
  return '{"ok":true}';
end $$;

create function public.agent_listing_suburbs(p_suburbs text[]) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare s text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select coalesce(array_agg(z.x order by z.o), '{}') into s from (select distinct on (lower(q.x)) q.x, q.o from (select public.report_suburb(u.x) x, u.o from unnest(p_suburbs) with ordinality u(x, o)) q where q.x <> '' order by lower(q.x), q.o) z;
  if cardinality(s) > 40 then raise exception 'At most 40 suburbs'; end if;
  if exists (select 1 from unnest(s) x where length(x) > 60 or x ~ '[0-9<>@]') then raise exception 'Type suburbs only, like Saint Clair'; end if;
  update public.listing_settings set suburbs = s, updated_at = now() where id;
  return to_jsonb(s);
end $$;

-- one listing. doors: the ones drawn on the page, each answered by door_marks
create function public.agent_listing(p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into h from public.for_sale_homes where id = p_id;
  if h.id is null or not public.listing_followed(h.id) then raise exception 'That listing isn''t here'; end if;
  return public.listing_json(h) || jsonb_build_object('run', (select d.id from public.door_runs d where d.home_id = h.id and d.ended_at is null), 'runs', (select count(*) from public.door_runs d where d.home_id = h.id), 'suburbs', (select to_jsonb(s.suburbs) from public.listing_settings s),
    -- the same number and street on the market under another suburb: it could be this home (agent_listing_same)
    'maybe', case when h.status in ('offered', 'for_sale') and h.addr_key ~ '^(lot ?)?[0-9]' then (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'address', q.address, 'suburb', q.suburb) order by q.created_at, q.id), '[]') from public.for_sale_homes q where q.id <> h.id and q.status in ('offered', 'for_sale') and split_part(q.addr_key, '|', 1) = split_part(h.addr_key, '|', 1) and public.listing_followed(q.id)) else '[]' end);
end $$;

create function public.agent_door_marks(p_home uuid, p_doors text[]) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into h from public.for_sale_homes where id = p_home;
  if h.id is null then raise exception 'That listing isn''t here'; end if;
  if cardinality(p_doors) > 60 then raise exception 'Too many doors at once'; end if;
  return public.door_marks(p_doors, h.suburb);
end $$;

create function public.agent_listing_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare o record; h public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or exists (select 1 from jsonb_object_keys(p) q where q not in ('address', 'suburb', 'agency', 'method')) then raise exception 'Add the address, suburb, agency and method only'; end if;
  perform public.listing_lock();
  select * into o from public.listing_put(p, 'hand', null, now());
  select * into h from public.for_sale_homes where id = o.id;
  return public.listing_json(h) || jsonb_build_object('known', not o.is_new);
end $$;

-- still | off | sold | not_now | back (Undo of off, sold or not_now)
create function public.agent_listing_answer(p_id uuid, p_answer text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare h public.for_sale_homes; a text := coalesce(p_answer, '');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if a not in ('still', 'off', 'sold', 'not_now', 'back') then raise exception 'Choose one'; end if;
  h := public.listing_home_take(p_id);
  if h.id is null or not public.listing_followed(h.id) then raise exception 'That listing isn''t here'; end if;
  if h.status = 'offered' then update public.for_sale_homes set status = 'for_sale' where id = h.id returning * into h; end if;   -- an answer makes it his (067's ticking), and finds its sale if that is filed
  if a = 'still' and h.status = 'for_sale' then perform public.agent_for_sale_save(h.id, '{"answer":"still"}');
  elsif a = 'off' then if h.status = 'for_sale' then perform public.agent_for_sale_save(h.id, '{"answer":"withdrawn"}'); end if;
  elsif a = 'sold' then
    -- he knows before the Sales library does. No sale is tied to it: when one comes, it is in the library on its own
    if h.status in ('for_sale', 'withdrawn') then update public.for_sale_homes set status = 'sold', sold_marked_at = now(), field_sources = field_sources || jsonb_build_object('sold', jsonb_build_object('source', 'tim', 'at', now(), 'said', true)) where id = h.id; end if;
  elsif a = 'not_now' then
    if h.status <> 'withdrawn' then raise exception 'Only one that came off can wait'; end if;
    update public.for_sale_homes set field_sources = jsonb_set(field_sources, '{withdrawn,not_now}', to_jsonb((now() at time zone 'Pacific/Auckland')::date)) where id = h.id and field_sources ? 'withdrawn';
  elsif a = 'back' then
    if h.field_sources->'withdrawn' ? 'not_now' and h.status = 'withdrawn' then update public.for_sale_homes set field_sources = field_sources #- '{withdrawn,not_now}' where id = h.id;
    elsif h.status in ('withdrawn', 'sold') then perform public.agent_for_sale_save(h.id, '{"answer":"back"}');
      update public.for_sale_homes set checked_on = h.checked_on where id = h.id; end if;   -- taking back a tap isn't checking it: the question stays
  end if;
  select * into h from public.for_sale_homes where id = p_id;
  return public.listing_json(h);
end $$;

-- two rows that are one home, its suburb said two ways: p_other comes off the list, and what its alerts said (and say next) counts on p_id. p_back: his Undo.
-- Nothing is moved or deleted: the row that goes says which home it is (field_sources.withdrawn.same)
create function public.agent_listing_same(p_id uuid, p_other uuid, p_back boolean default false) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare h public.for_sale_homes; x public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform public.listing_lock();
  h := public.listing_home_take(p_id); x := public.listing_home_take(p_other);
  if h.id is null or x.id is null or h.id = x.id or not public.listing_followed(x.id) then raise exception 'That listing isn''t here'; end if;
  if coalesce(p_back, false) then
    if x.status <> 'withdrawn' or x.field_sources->'withdrawn'->>'same' is distinct from h.id::text then raise exception 'They are two homes already'; end if;
    if exists (select 1 from public.for_sale_homes q where q.status in ('offered', 'for_sale') and q.addr_key = x.addr_key) then raise exception 'This home is already on the list again'; end if;
    update public.for_sale_homes set status = 'for_sale', field_sources = field_sources - 'withdrawn' where id = x.id;
  elsif x.field_sources->'withdrawn'->>'same' is distinct from h.id::text then
    if h.status not in ('offered', 'for_sale') or x.status <> 'for_sale' or h.addr_key is null or h.addr_key !~ '^(lot ?)?[0-9]' or split_part(h.addr_key, '|', 1) is distinct from split_part(x.addr_key, '|', 1) then raise exception 'They aren''t the same number and street'; end if;
    if exists (select 1 from public.appraisal_comps c where c.for_sale_id = x.id) then raise exception 'The other one is on an appraisal. Open that one, and say this is the same home from there'; end if;
    if exists (select 1 from public.door_runs d where d.home_id = x.id and d.ended_at is null) then raise exception 'You have a run that isn''t finished round the other one. End it first'; end if;
    update public.for_sale_homes set status = 'withdrawn', field_sources = field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'tim', 'at', now(), 'why', 'removed', 'same', h.id)) where id = x.id;
  end if;
  return public.agent_listing(h.id);
end $$;

-- ═══════════════ runs ═══════════════
create function public.door_run_json(d public.door_runs) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.for_sale_homes; mk jsonb;
begin
  select * into h from public.for_sale_homes where id = d.home_id;
  mk := public.door_marks(array(select (x->>'a') || case when d.suburb <> '' then ', ' || d.suburb else '' end from jsonb_array_elements(d.doors) with ordinality q(x, o) order by o), d.suburb);
  return jsonb_build_object('id', d.id, 'home_id', d.home_id, 'address', h.address, 'suburb', d.suburb, 'size', d.size, 'guess', d.guess, 'started_at', d.started_at, 'ended_at', d.ended_at, 'key', d.client_key,
    'doors', (select jsonb_agg(x || ((mk->(o::int - 1)) - 'a') || coalesce((select jsonb_build_object('result', k.result, 'at', k.at, 'met', exists (select 1 from public.crm_communications m where m.client_key = k.met_key and m.removed_at is null)) from public.door_knocks k where k.run_id = d.id and k.address = x->>'a' order by k.at desc, k.created_at desc, k.id limit 1), '{}') order by o)
      from jsonb_array_elements(d.doors) with ordinality q(x, o)));
end $$;

-- { home, size, guess, doors: [ { a, n, side, flats } ] in walking order, key }. The same key again, or one unfinished for that listing, answers with that run
create function public.agent_door_run_start(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare h public.for_sale_homes; d public.door_runs; k text := coalesce(p->>'key', ''); ds jsonb := '[]'; x jsonb; a text; r jsonb; rd record; seen text[] := '{}';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if k !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That run''s key is not right'; end if;
  perform public.listing_lock();
  select * into d from public.door_runs where client_key = k;
  if d.id is null then select * into h from public.for_sale_homes where id = public.diary_uuid(p->>'home'); if h.id is null then raise exception 'That listing isn''t here'; end if;
    select * into d from public.door_runs where home_id = h.id and ended_at is null; end if;
  if d.id is not null then return public.door_run_json(d) || '{"already":true}'; end if;
  if coalesce(p->>'size', '') not in ('20', '30') then raise exception 'Choose 20 or 30 doors'; end if;
  if jsonb_typeof(p->'doors') is distinct from 'array' or jsonb_array_length(p->'doors') not between 1 and 40 then raise exception 'There are no doors to knock here'; end if;
  for x in select q.value from jsonb_array_elements(p->'doors') q loop
    a := btrim(regexp_replace(coalesce(x->>'a', ''), '\s+', ' ', 'g')); select * into rd from public.door_read(a);
    if length(a) not between 3 and 200 or a ~ '[<>@]' or rd.toks = '{}' or rd.street = '' then raise exception 'Check the house numbers'; end if;
    continue when lower(a) = any (seen); seen := seen || lower(a);
    ds := ds || jsonb_strip_nulls(jsonb_build_object('a', a, 'n', upper(rd.toks[1]), 'side', case when x->>'side' in ('own', 'over', 'self') then x->>'side' else 'own' end, 'flats', case when x->>'flats' ~ '^[1-9]\d{0,2}$' then (x->>'flats')::int end));
  end loop;
  insert into public.door_runs (home_id, suburb, size, guess, doors, client_key) values (h.id, h.suburb, (p->>'size')::int, coalesce(p->>'guess' = 'true', false), ds, k) returning * into d;
  r := public.door_run_json(d);
  if not exists (select 1 from jsonb_array_elements(r->'doors') q where not coalesce((q->>'out')::boolean, false) and not coalesce((q->>'listed')::boolean, false)) then raise exception 'There are no doors left to knock here'; end if;
  return r || '{"already":false}';
end $$;

create function public.agent_door_run(p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare d public.door_runs;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into d from public.door_runs where id = p_id; if d.id is null then raise exception 'That run isn''t here'; end if;
  return public.door_run_json(d);
end $$;

-- { key, run, door, result, at, met_key }: one tap. It may come late, twice or out of order, and after the run has ended: it is what happened at the door
create function public.agent_door_tick(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare d public.door_runs; k text := coalesce(p->>'key', ''); w timestamptz; i uuid; was boolean := false; a text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if k !~ '^[A-Za-z0-9_-]{8,64}$' or coalesce(p->>'met_key', 'xxxxxxxx') !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That tap''s key is not right'; end if;
  if coalesce(p->>'result', '') not in ('talked', 'nobody', 'card', 'skip') then raise exception 'Choose what happened'; end if;
  select * into d from public.door_runs where id = public.diary_uuid(p->>'run'); if d.id is null then raise exception 'That run isn''t here'; end if;
  select x->>'a' into a from jsonb_array_elements(d.doors) x where x->>'a' = p->>'door'; if a is null then raise exception 'That door isn''t on this run'; end if;
  begin w := (p->>'at')::timestamptz; exception when others then raise exception 'Check the time'; end;
  w := greatest(least(coalesce(w, now()), now()), d.started_at);   -- a phone with the wrong time
  insert into public.door_knocks (run_id, address, addr_key, result, at, met_key, client_key) values (d.id, a, public.sales_addr_key(a, d.suburb), p->>'result', w, p->>'met_key', k) on conflict (client_key) do nothing returning id into i;
  if i is null then select q.id into i from public.door_knocks q where q.client_key = k; was := true; end if;
  return jsonb_build_object('id', i, 'already', was, 'result', (select q.result from public.door_knocks q where q.run_id = d.id and q.address = a order by q.at desc, q.created_at desc, q.id limit 1));
end $$;

create function public.agent_door_run_end(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.door_runs set ended_at = now() where id = p_id and ended_at is null;
  if not exists (select 1 from public.door_runs where id = p_id) then raise exception 'That run isn''t here'; end if;
  return '{"ok":true}';
end $$;

-- his runs, newest first, and is it working: the last 90 days
create function public.agent_door_runs() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare since timestamptz := now() - interval '90 days'; w jsonb; l jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with d as (select distinct on (k.run_id, k.address) k.* from public.door_knocks k where k.at >= since order by k.run_id, k.address, k.at desc, k.created_at desc, k.id), n as (select d.* from d where d.result <> 'skip')
  select jsonb_build_object('listings', (select count(distinct r.home_id) from public.door_runs r where r.id in (select n.run_id from n)), 'doors', (select count(distinct coalesce(n.addr_key, n.address)) from n), 'talked', (select count(distinct coalesce(n.addr_key, n.address)) from n where n.result = 'talked'),
      'leads', (select count(distinct x.lead_id) from public.door_knocks k join public.crm_communications m on m.client_key = k.met_key and m.removed_at is null join public.crm_communication_links x on x.communication_id = m.id where k.at >= since and x.lead_id is not null),
      -- a home that came on after he knocked at that very door
      'came_on', (select count(distinct h.addr_key) from public.for_sale_homes h where h.addr_key in (select n.addr_key from n) and public.listing_followed(h.id) and (select min(s.seen_at) from public.listing_sightings s left join public.listing_alerts a on a.id = s.alert_id where s.home_id = h.id and a.undone_at is null) > (select min(k.at) from public.door_knocks k where k.addr_key = h.addr_key and k.result <> 'skip'))) into w;
  select coalesce(jsonb_agg(z.j order by z.s desc), '[]') into l from (select r.started_at s, jsonb_build_object('id', r.id, 'home_id', r.home_id, 'address', h.address, 'suburb', r.suburb, 'started_at', r.started_at, 'ended_at', r.ended_at, 'size', r.size,
      'done', (select count(*) from (select distinct on (k.address) k.result from public.door_knocks k where k.run_id = r.id order by k.address, k.at desc, k.created_at desc, k.id) q where q.result <> 'skip'), 'talked', (select count(*) from (select distinct on (k.address) k.result from public.door_knocks k where k.run_id = r.id order by k.address, k.at desc, k.created_at desc, k.id) q where q.result = 'talked')) j
    from public.door_runs r left join public.for_sale_homes h on h.id = r.home_id order by r.started_at desc limit 50) z;
  return jsonb_build_object('working', w, 'runs', l);
end $$;

-- ═══════════════ the live functions this changes: each found as it was written from, and only these words of it changed ═══════════════
do $change$
declare r record; d text; was text := '';
begin
  for r in select * from (values
    (1, 'public.for_sale_json(public.for_sale_homes, jsonb)', '5e6beb766dde93bb96a156500af62b5e', $a$'ask', h.status = 'for_sale' and td$a$, $b$'ask', h.status = 'for_sale' and not public.listing_followed(h.id) and td$b$),
    (2, 'public.agent_for_sale_list(jsonb)', '30a1c231f2fea27387e3c812e8518801', $a$>= 84 ask,$a$, $b$>= 84 and not public.listing_followed(h.id) ask,$b$),
    (3, 'public.agent_for_sale_list(jsonb)', '', $a$coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed'))$a$, $b$coalesce(h.field_sources->'withdrawn'->>'why', '') = 'removed')
        and case f->>'from' when 'mine' then not public.listing_only_alert(h) when 'alert' then public.listing_followed(h.id) else true end)   -- 141$b$),
    (4, 'public.agent_for_sale_near(uuid)', 'a3d29f6e856ed07311fd47c16cfd0b71', $a$then 1 else 2 end g$a$, $b$then case when public.listing_only_alert(h) then 3 else 1 end when public.listing_only_alert(h) then 4 else 2 end g$b$),
    (5, 'public.agent_for_sale_near(uuid)', '', $a$o.address collate "C", o.id) n from o)$a$, $b$o.address collate "C", o.id) n from o where o.g < 4)   -- 141: an alert's home comes after his own, and only near here$b$),
    (6, 'public.agent_for_sale_near(uuid)', '', $a$when 1 then 'suburb' else 'other' end$a$, $b$when 1 then 'suburb' when 3 then 'alert' else 'other' end$b$),
    (7, 'public.agent_for_sale_offer(uuid, jsonb)', '5ca61ad8bdd7cd27f9e1f59b148e37ba', $a$            gathered_at = greatest(h.gathered_at, x.gathered_at)
$a$, $b$            gathered_at = greatest(h.gathered_at, x.gathered_at), source = case when h.source = 'alert' then src else h.source end   -- 141: in his pack, so his now
$b$),
    (8, 'public.agent_for_sale_request(uuid, text[])', '20450e2975970be9135a78ba799a9b68', $a$      if found and h.status = 'for_sale' then
$a$, $b$      if found and h.status = 'for_sale' then
        if h.source = 'alert' then update public.for_sale_homes set source = 'tim' where id = h.id; end if;   -- 141: he asked for it by name, so it is his now
$b$),
    (9, 'public.claude_add(text, jsonb)', 'aca3da9ef81f53730925af555c3a8893', $a$    return public.claude_file('entry', 'waiting', ws, tg, dt, null, pr);
$a$, $b$    return public.claude_file('entry', 'waiting', ws, tg, dt, null, pr);
  elsif p_what = 'add_listings' then return public.claude_listings(p);   -- 141
$b$),
    (10, 'public.claude_do(text, text, jsonb)', '3e0ef643bb3887c5a046c0849dc66317', $a$where at > now() - interval '24 hours' order by$a$, $b$where at > now() - interval '24 hours' and kind <> 'listings' order by$b$),
    (11, 'public.claude_do(text, text, jsonb)', '', $a$and state in ('in', 'waiting') and id is distinct$a$, $b$and kind <> 'listings' and state in ('in', 'waiting') and id is distinct$b$),
    (12, 'public.claude_undo_do(uuid, text)', 'c0fc144cd191ae895ec46987017f0cce', $a$  if f.state = 'in' and f.kind = 'step' then
$a$, $b$  if f.state = 'in' and f.kind = 'listings' then md := md || public.listing_alert_undo((md->>'alert')::uuid);   -- 141
  elsif f.state = 'in' and f.kind = 'step' then
$b$),
    (13, 'public.agent_claude_undo(uuid, boolean)', '7d6e7b70bab5d385ecd9191fecb2c89e', $a$  if st = 'in' and f.kind = 'step' then
$a$, $b$  if st = 'in' and f.kind = 'listings' then perform public.listing_alert_back((md->>'alert')::uuid, md->'gone'); md := md - 'gone' - 'kept';   -- 141
  elsif st = 'in' and f.kind = 'step' then
$b$)) v(o, sig, print, find, put) order by o loop
    if r.print <> '' and (select md5(prosrc) from pg_proc where oid = r.sig::regprocedure) <> r.print then raise exception '% is not the text this was written for: look again before changing it', r.sig; end if;
    d := pg_get_functiondef(r.sig::regprocedure);
    if (length(d) - length(replace(d, r.find, ''))) <> length(r.find) then raise exception '% : not found once: %', r.sig, r.find; end if;
    execute replace(d, r.find, r.put);
  end loop;
end $change$;

do $grants$
declare r record;
begin
  for r in select p.oid::regprocedure as sig, p.proname as n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'listing\_%' or p.proname like 'door\_%' or p.proname like 'agent\_listing%' or p.proname like 'agent\_door\_%' or p.proname = 'claude_listings') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.sig);
    if r.n like 'agent\_%' then execute format('grant execute on function %s to authenticated', r.sig); end if;
  end loop;
end $grants$;
