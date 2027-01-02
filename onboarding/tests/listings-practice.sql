-- Rollback test for migration 141 (new listings, and the doors round them). tests/listings-rollback.js puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and agencies only; no email is read and none is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; r record; agent text; other text; claude text := '{"email":"Claude","role":"service_role"}'; t0 timestamptz := now() - interval '2 hours'; td date := (now() at time zone 'Pacific/Auckland')::date;
  b_funcs text; b_trg text; b_pol text; b_tab text; b_homes text; b_stops text; b_people text; n0 int; h1 uuid; h2 uuid; h3 uuid; f1 uuid; f2 uuid; a1 uuid; a2 uuid; x uuid; w uuid; c uuid; st uuid; run uuid; cn uuid; pr text := encode(sha256('rb-listings-pass'::bytea), 'hex');
  chg text[] := array['for_sale_json', 'agent_for_sale_list', 'agent_for_sale_near', 'agent_for_sale_offer', 'agent_for_sale_request', 'claude_add', 'claude_do', 'claude_undo_do', 'agent_claude_undo']; nm text; outs text; d text[]; i int;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  other := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (chg);
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into b_people from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (chg);
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(q.table_name || q.column_name || q.data_type, ',' order by q.table_name, q.ordinal_position)) into b_tab from information_schema.columns q where q.table_schema = 'public';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_homes from public.for_sale_homes q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_stops from public.outreach_stops q; select count(*) into n0 from public.for_sale_homes;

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

create function public.listing_only_alert(h public.for_sale_homes) returns boolean language sql stable security definer set search_path to 'public' as $$
  select h.source = 'alert' and not exists (select 1 from public.appraisal_comps c where c.for_sale_id = h.id) $$;

create function public.listing_line(p jsonb, p_key text, p_max int) returns text language plpgsql immutable set search_path to 'public' as $$
declare v text;
begin
  if p->p_key is null or jsonb_typeof(p->p_key) = 'null' then return ''; end if;
  if jsonb_typeof(p->p_key) <> 'string' then raise exception '% must be words', initcap(p_key); end if;
  v := btrim(regexp_replace(regexp_replace(p->>p_key, '[[:cntrl:]]', ' ', 'g'), '\s+', ' ', 'g'));
  if length(v) > p_max then raise exception '% is too long', initcap(p_key); end if;
  if v ~* '(https?:|www\.|@|<|>)' or v ~* '\y[a-z0-9-]+\.(co\.nz|net\.nz|org\.nz|govt\.nz|ac\.nz|geek\.nz|maori\.nz|nz|com|net|org|info|biz|io|co|kiwi|homes|house|realestate|property|au|uk|app|me)\y(?!\.?\s*[0-9])' then raise exception '% has a link or an email address in it', initcap(p_key); end if;
  if v ~ '(^|[^0-9,.$])(\+|00)[ .()-]*6[ .()-]*4([ .()-]*[0-9]){7,}' or v ~ '(^|[^0-9,.$])\(?0([ .()-]*[0-9]){7,}' or (p_key <> 'price' and v ~ '[0-9]([ .()-]*[0-9]){6,}') then raise exception '% has a phone number in it', initcap(p_key); end if;
  return v;
end $$;

create function public.listing_count(p jsonb, p_key text, p_max int) returns numeric language plpgsql immutable set search_path to 'public' as $$
begin
  if p->p_key is null or jsonb_typeof(p->p_key) = 'null' then return null; end if;
  if p->>p_key !~ '^[0-9]{1,2}(\.5)?$' or (p->>p_key)::numeric > p_max then raise exception '% must be a number', initcap(p_key); end if;
  return (p->>p_key)::numeric;
end $$;

create function public.listing_price(p text) returns integer language sql immutable set search_path to 'public' as $$
  select case when v ~ '^\$? ?([0-9]{1,3}(,[0-9]{3})+|[0-9]{5,9})$' and length(regexp_replace(v, '\D', '', 'g')) between 5 and 9 then regexp_replace(v, '\D', '', 'g')::integer end
    from (select btrim(regexp_replace(lower(btrim(coalesce(p, ''))), '^(asking price|asking|fixed price|sale price|for sale|price)[ :-]*', '')) v) z $$;

create function public.listing_link(p jsonb, p_site text) returns text language plpgsql immutable set search_path to 'public' as $$
declare v text := case when jsonb_typeof(p->'link') = 'string' then btrim(p->>'link') end;
begin
  if p->'link' is null or jsonb_typeof(p->'link') = 'null' or v = '' then return null; end if;
  if v is null or length(v) > 2000 or v !~ ('^https://(www\.)?' || case p_site when 'realestate' then 'realestate\.co\.nz' else 'trademe\.co\.nz' end || '/[!-~]*$') then raise exception 'The link must be the advert''s own page on that site'; end if;
  v := regexp_replace(v, '[?#].*$', '');
  if length(v) > 500 then raise exception 'The link is too long'; end if;
  return v;
end $$;

create function public.listing_place(p_address text, p_suburb text, out address text, out suburb text) language plpgsql immutable set search_path to 'public' as $$
declare s text[] := regexp_split_to_array(btrim(coalesce(p_address, ''), ' ,'), '\s*,\s*'); n int;
begin
  n := cardinality(s); suburb := public.report_suburb(regexp_replace(coalesce(p_suburb, ''), '\s*,\s*(dunedin( city)?|otago).*$', '', 'i'));
  while n > 1 and lower(s[n]) ~ '^((dunedin( city)?|new zealand|nz|otago|aotearoa)\s*)*([0-9]{4})?$' loop n := n - 1; end loop;
  if suburb = '' and n > 1 then suburb := public.report_suburb(s[n]); n := n - 1;
  elsif n > 1 and lower(public.report_suburb(s[n])) = lower(suburb) then n := n - 1; end if;
  address := array_to_string(s[1:n], ', ');
end $$;

create function public.listing_is_place(p text) returns boolean language plpgsql immutable set search_path to 'public' as $$
begin
  return (select case when d.toks <> '{}' then d.street <> '' and (d.typed or cardinality(d.pre) <= 3) when p ~* '^lot\s' then p ~* '^lot\s+[0-9]+[a-z]?\y.*[a-z]{2}' else d.typed and cardinality(d.pre) <= 5 and d.raw = '{}' end from public.door_read(p) d);
end $$;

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

  if lk is not null then select s.home_id into hid from public.listing_sightings s join public.for_sale_homes q on q.id = s.home_id where s.link = lk and q.status in ('offered', 'for_sale')
      and (q.field_sources->'address'->>'corrected' = 'true' or q.field_sources->'suburb'->>'corrected' = 'true') order by s.created_at desc limit 1; end if;
  if hid is null then select q.id into hid from public.for_sale_homes q where q.status in ('offered', 'for_sale') and public.listing_same(q, k, a, sb, lk) order by exists (select 1 from public.listing_sightings s where s.home_id = q.id and s.link = lk) desc, q.created_at, q.id limit 1; end if;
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

create function public.door_fits(m_toks text[], m_street text, m_pre text[], d_toks text[], d_street text, d_pre text[], p_all text[]) returns boolean language sql immutable set search_path to 'public' as $$
  select m_street <> '' and d_street <> '' and (m_street = any (d_pre) or d_street = any (m_pre))
    and exists (select 1 from unnest(m_toks) a(t), unnest(d_toks) b(t) where a.t = b.t or (rtrim(a.t, 'abcdefghijklmnopqrstuvwxyz') = rtrim(b.t, 'abcdefghijklmnopqrstuvwxyz') and not a.t = any (p_all))) $$;

create function public.door_numbers(p text) returns text[] language sql immutable set search_path to 'public' as $$
  select string_to_array(btrim(regexp_replace(coalesce(p, ''), '[^0-9]+', ' ', 'g')), ' ') || case when p ~* '[0-9][a-z]?\s*([-–—‑‐−]|to|and|&|through|thru|till?|until)\s*([0-9]+[a-z]?/)?[0-9]' then array['-'] else '{}' end $$;

create function public.door_might(m_raw int[], m_flat text, d_toks text[], d_main text) returns boolean language sql immutable set search_path to 'public' as $$
  select d_main <> '' and position(d_main in m_flat) > 0 and m_raw && array(select rtrim(q, 'abcdefghijklmnopqrstuvwxyz')::int from unnest(d_toks) q) $$;

create function public.door_person_no(p_contact uuid) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare k uuid := coalesce(public.person_kept(p_contact), p_contact); c public.crm_contacts;
begin
  for c in select x.* from public.crm_contacts x where x.id = any (public.outreach_person_all(k) || p_contact) loop
    if c.status in ('do_not_contact', 'deceased') or coalesce((public.lockedon_on(c.id)).state, '') in ('matched', 'check') or exists (select 1 from public.outreach_stops s where s.contact_id = c.id and s.lifted_at is null) then return true; end if;
    if c.archived_at is null and not coalesce((public.person_reach_do(c.id)->>'ok')::boolean, false) then return true; end if;
  end loop;
  return false;
end $$;

create function public.door_marks(p_doors text[], p_suburb text, p_know boolean default true) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare res jsonb := '[]'; sb text := public.sales_suburb_norm(p_suburb); hits jsonb; mk jsonb; r record; ids uuid[]; ppl uuid[]; rows_ uuid[]; nm text[]; is_out boolean; kn jsonb; fine bigint[];
begin
  if p_doors is null or cardinality(p_doors) = 0 then return res; end if;
  if cardinality(p_doors) > 2000 then raise exception 'Too many doors at once'; end if;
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
        or exists (select 1 from public.outreach_rows w, jsonb_array_elements(mk) s, lateral (select array(select jsonb_array_elements_text(s->'f')) f) z where w.id = any (rows_)
          and not exists (select 1 from jsonb_array_elements(w.flags) fl where fl->>'stop' = s->>'id' and coalesce((fl->>'ok')::boolean, false)) and public.outreach_stop_level(z.f, null, w.folds, w.name_words, null) > 0);
    end if;
    if is_out then res := res || jsonb_build_object('a', r.a, 'out', true); continue; end if;
    if not p_know then res := res || jsonb_build_object('a', r.a, 'out', false); continue; end if;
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

create function public.listing_short(p_since timestamptz) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('site', a.site, 'on', (a.received_at at time zone 'Pacific/Auckland')::date, 'said', a.said, 'listed', a.listed - a.refused, 'missing', greatest(0, coalesce(a.said, 0) - a.listed) + a.refused, 'unread', a.refused) order by a.received_at desc), '[]')
    from public.listing_alerts a where a.undone_at is null and (a.said > a.listed or a.refused > 0) and a.created_at > p_since $$;

create function public.listing_unsold() returns table (id uuid, ask boolean, off boolean) language sql stable security definer set search_path to 'public' as $$
  with td as (select (now() at time zone 'Pacific/Auckland')::date d)
  select h.id, h.status <> 'withdrawn' and td.d - greatest(h.listed_on, h.checked_on) >= 84, h.status = 'withdrawn' from public.for_sale_homes h, td
   where public.listing_followed(h.id) and ((h.status in ('offered', 'for_sale') and td.d - h.listed_on >= 84)
     or (h.status = 'withdrawn' and h.field_sources->'withdrawn'->>'source' = 'tim' and coalesce(h.field_sources->'withdrawn'->>'why', '') <> 'removed' and coalesce((h.field_sources->'withdrawn'->>'not_now')::date, '-infinity') < td.d - 30
       and not exists (select 1 from public.for_sale_homes x where x.id <> h.id and x.status in ('offered', 'for_sale', 'sold') and x.addr_key = h.addr_key and x.created_at > h.created_at))) $$;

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
        || case when h.status = 'withdrawn' then jsonb_build_object('out', h.id = any (no)) else '{}' end else '{}' end order by q.o), '[]')
      from unnest(ids) with ordinality q(i, o) join public.for_sale_homes h on h.id = q.i));
end $$;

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

create function public.agent_listing(p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.for_sale_homes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into h from public.for_sale_homes where id = p_id;
  if h.id is null or not public.listing_followed(h.id) then raise exception 'That listing isn''t here'; end if;
  return public.listing_json(h) || jsonb_build_object('run', (select d.id from public.door_runs d where d.home_id = h.id and d.ended_at is null), 'runs', (select count(*) from public.door_runs d where d.home_id = h.id), 'suburbs', (select to_jsonb(s.suburbs) from public.listing_settings s),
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

create function public.door_run_json(d public.door_runs) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare h public.for_sale_homes; mk jsonb;
begin
  select * into h from public.for_sale_homes where id = d.home_id;
  mk := public.door_marks(array(select (x->>'a') || case when d.suburb <> '' then ', ' || d.suburb else '' end from jsonb_array_elements(d.doors) with ordinality q(x, o) order by o), d.suburb);
  return jsonb_build_object('id', d.id, 'home_id', d.home_id, 'address', h.address, 'suburb', d.suburb, 'size', d.size, 'guess', d.guess, 'started_at', d.started_at, 'ended_at', d.ended_at, 'key', d.client_key,
    'doors', (select jsonb_agg(x || ((mk->(o::int - 1)) - 'a') || coalesce((select jsonb_build_object('result', k.result, 'at', k.at, 'met', exists (select 1 from public.crm_communications m where m.client_key = k.met_key and m.removed_at is null)) from public.door_knocks k where k.run_id = d.id and k.address = x->>'a' order by k.at desc, k.created_at desc, k.id limit 1), '{}') order by o)
      from jsonb_array_elements(d.doors) with ordinality q(x, o)));
end $$;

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

create function public.agent_door_runs() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare since timestamptz := now() - interval '90 days'; w jsonb; l jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with d as (select distinct on (k.run_id, k.address) k.* from public.door_knocks k where k.at >= since order by k.run_id, k.address, k.at desc, k.created_at desc, k.id), n as (select d.* from d where d.result <> 'skip')
  select jsonb_build_object('listings', (select count(distinct r.home_id) from public.door_runs r where r.id in (select n.run_id from n)), 'doors', (select count(distinct coalesce(n.addr_key, n.address)) from n), 'talked', (select count(distinct coalesce(n.addr_key, n.address)) from n where n.result = 'talked'),
      'leads', (select count(distinct x.lead_id) from public.door_knocks k join public.crm_communications m on m.client_key = k.met_key and m.removed_at is null join public.crm_communication_links x on x.communication_id = m.id where k.at >= since and x.lead_id is not null),
      'came_on', (select count(distinct h.addr_key) from public.for_sale_homes h where h.addr_key in (select n.addr_key from n) and public.listing_followed(h.id) and (select min(s.seen_at) from public.listing_sightings s left join public.listing_alerts a on a.id = s.alert_id where s.home_id = h.id and a.undone_at is null) > (select min(k.at) from public.door_knocks k where k.addr_key = h.addr_key and k.result <> 'skip'))) into w;
  select coalesce(jsonb_agg(z.j order by z.s desc), '[]') into l from (select r.started_at s, jsonb_build_object('id', r.id, 'home_id', r.home_id, 'address', h.address, 'suburb', r.suburb, 'started_at', r.started_at, 'ended_at', r.ended_at, 'size', r.size,
      'done', (select count(*) from (select distinct on (k.address) k.result from public.door_knocks k where k.run_id = r.id order by k.address, k.at desc, k.created_at desc, k.id) q where q.result <> 'skip'), 'talked', (select count(*) from (select distinct on (k.address) k.result from public.door_knocks k where k.run_id = r.id order by k.address, k.at desc, k.created_at desc, k.id) q where q.result = 'talked')) j
    from public.door_runs r left join public.for_sale_homes h on h.id = r.home_id order by r.started_at desc limit 50) z;
  return jsonb_build_object('working', w, 'runs', l);
end $$;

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

  -- ── what it leaves alone ──
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (chg)
    and p.proname !~ '^(listing_|door_|agent_listing|agent_door_|claude_listings$)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_people = (select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (chg))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the nine it changed may be called by whoever could before'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgrelid not in ('public.listing_sightings'::regclass, 'public.door_knocks'::regclass))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public' and tablename !~ '^(listing_|door_)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(q.table_name || q.column_name || q.data_type, ',' order by q.table_name, q.ordinal_position)) from information_schema.columns q where q.table_schema = 'public' and q.table_name !~ '^(listing_|door_)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no column of another table changed'); end if;
  if coalesce(( b_homes = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.for_sale_homes q) and b_stops = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.outreach_stops q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his For-sale list as it was'); end if;
  if coalesce(( (select suburbs = array['Maori Hill', 'Glenleith', 'Dalmore', 'Pine Hill', 'Liberton', 'Saint Clair'] from public.listing_settings)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his six suburbs'); end if;
  if coalesce(( (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef and p.proconfig = array['search_path=public'] and p.prosrc ~ 'if not public\.is_agent\(\) then raise') and count(*) = 14 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_listing|agent_door_)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim''s own functions: signed in only'); end if;
  if coalesce(( (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(listing_|door_|claude_listings$)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the inside ones: nobody'); end if;
  if coalesce(( (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert') and not has_table_privilege('authenticated', c.oid, 'update') and not has_table_privilege('authenticated', c.oid, 'delete') and not has_table_privilege('anon', c.oid, 'select') and not has_table_privilege('service_role', c.oid, 'select')) and count(*) = 5
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname ~ '^(listing_|door_)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the tables: read only, by him'); end if;
  perform set_config('request.jwt.claims', other, true);
  foreach nm in array array['agent_listings_home()', 'agent_listings()', 'agent_listings_looked()', 'agent_listing_suburbs(null)', 'agent_listing(null)', 'agent_listing_same(null, null)', 'agent_door_marks(null, null)', 'agent_listing_add(null)', 'agent_listing_answer(null, null)', 'agent_door_run_start(null)', 'agent_door_run(null)', 'agent_door_tick(null)', 'agent_door_run_end(null)', 'agent_door_runs()'] loop
    begin execute  'select public.' || nm; bad := bad || E'\n' || upper(nm || ' by somebody else') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(nm || ' by somebody else') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; end loop;

  -- ── one email ──
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_add('add_listings', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-1', 'received_at', to_char(t0 at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'said', '5', 'homes', jsonb_build_array(
    '{"address":"40 Rbell Street","suburb":"Maori Hill","agency":"Rb Harbour Realty","method":"Deadline sale","price":"Deadline sale","type":"House","beds":3,"baths":1,"link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street?utm=secret#x"}'::jsonb,
    '{"address":"7 Rbayle Road, St Clair, Dunedin","suburb":"St Clair","method":"Asking price","price":"Asking price $650,000","type":"Unit","beds":"2"}'::jsonb,
    '{"address":"9 Rbcroft Street","suburb":"Rbvale","price":"Enquiries over $500,000"}'::jsonb)));
  a1 := (select id from public.listing_alerts where email_id = 'rb-mail-1'); f1 := (j->>'id')::uuid;
  if coalesce(( j @> '{"new":3,"known":0,"missing":2,"kind":"listings"}' and f1 is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('three new, two missing'); end if;
  select id into h1 from public.for_sale_homes where address = '40 Rbell Street'; select id into h2 from public.for_sale_homes where address = '7 Rbayle Road'; select id into h3 from public.for_sale_homes where address = '9 Rbcroft Street';
  if coalesce(( (select source = 'alert' and status = 'for_sale' and suburb = 'Maori Hill' and method = 'Deadline sale' and price is null and bedrooms = 3 and bathrooms = 1 and agency = 'Rb Harbour Realty' and listed_on = (t0 at time zone 'Pacific/Auckland')::date and ad_text = '' and photos = '[]' and source_url = 'https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first, its facts'); end if;
  if coalesce(( (select suburb = 'Saint Clair' and price = 650000 and bedrooms = 2 from public.for_sale_homes where id = h2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the second: its suburb as the portal spells it, and its price'); end if;
  if coalesce(( (select price is null from public.for_sale_homes where id = h3) and (select price_words = 'Enquiries over $500,000' from public.listing_sightings where home_id = h3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the third: words are not a price'); end if;
  if coalesce(( (select count(*) = 1 and bool_and(words like '3 new homes from realestate.co.nz, %. 2 more weren''t in the email' and kind = 'listings' and state = 'in') from public.claude_filings where id = f1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('filed once, as Claude''s'); end if;
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-1', 'received_at', t0::text, 'homes', '[{"address":"11 Rbother Street","suburb":"Rbvale"}]'::jsonb));
  if coalesce(( j @> '{"already":true,"new":0,"known":3,"missing":2}' and not exists (select 1 from public.for_sale_homes where address = '11 Rbother Street')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same email twice is filed once'); end if;

  -- ── the other site, and the same home twice ──
  j := public.claude_listings(jsonb_build_object('site', 'trademe', 'email_id', 'rb-mail-1', 'received_at', (t0 + interval '1 hour')::text, 'said', 2, 'homes', '[{"address":"40 Rbell St, Maori Hill, Dunedin City","suburb":"Maori Hill","beds":4,"link":"https://www.trademe.co.nz/a/property/residential/sale/otago/dunedin/maori-hill/listing/5200001"},{"address":"40 Rbell Street","suburb":"Maori Hill"}]'::jsonb)); f2 := (j->>'id')::uuid; a2 := (select id from public.listing_alerts where site = 'trademe' and email_id = 'rb-mail-1');
  if coalesce(( j @> '{"new":0,"known":1,"missing":0}' and (select count(*) = 1 from public.for_sale_homes where address ~ '^40 Rbell')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home on both sites is one home'); end if;
  if coalesce(( (select bedrooms = 4 and source_url like '%realestate%' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a later alert''s figure is taken'); end if;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_listing(h1);
  if coalesce(( j->'sites' @> '[{"site":"realestate","link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street"},{"site":"trademe"}]' and jsonb_array_length(j->'sites') = 2 and j->>'price_words' = 'Deadline sale' and j->>'home_type' = 'House' and (j->>'mine')::boolean and (j->>'days')::int = td - (t0 at time zone 'Pacific/Auckland')::date), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the page says both sites'); end if;
  if coalesce(( not exists (select 1 from public.listing_sightings where link ~ '[?#]')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing of the reader in a link'); end if;
  update public.for_sale_homes set bedrooms = 5, field_sources = field_sources || '{"bedrooms":{"source":"tim","corrected":true}}' where id = h1;
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-2', 'received_at', (t0 + interval '90 minutes')::text, 'homes', '[{"address":"40A Rbell Street","suburb":"Maori Hill","beds":2},{"address":"40 Rbell Street","suburb":"Maori Hill","beds":3,"method":"Auction"}]'::jsonb));
  if coalesce(( j @> '{"new":1,"known":1}' and (select bedrooms = 5 and method = 'Auction' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his correction stays, and 40A is another home'); end if;

  -- ── what is refused: that home only, told by its place in the list and why, and counted ──
  select count(*) into n0 from public.for_sale_homes;
  for r in select * from (values
      ('a photo', '{"address":"1 Rbno Street","suburb":"Rbvale","photo":"https://x"}', 'Only the address'), ('an agent''s name', '{"address":"1 Rbno Street","suburb":"Rbvale","agent":"Rb Person"}', 'Only the address'), ('advert words', '{"address":"1 Rbno Street","suburb":"Rbvale","text":"Sunny"}', 'Only the address'),
      ('no address', '{"suburb":"Rbvale"}', 'no address'), ('no suburb', '{"address":"1 Rbno Street"}', 'no suburb'), ('another site''s link', '{"address":"1 Rbno Street","suburb":"Rbvale","link":"https://www.trademe.co.nz/a/1"}', 'own page'), ('a look-alike link', '{"address":"1 Rbno Street","suburb":"Rbvale","link":"https://www.realestate.co.nz.example.com/1"}', 'own page'),
      ('an email address in a field', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"rb@example.com"}', 'link or an email'), ('beds in words', '{"address":"1 Rbno Street","suburb":"Rbvale","beds":"three"}', 'must be a number'), ('a home that isn''t one', '"1 Rbno Street"', 'not written as a home'),
      ('a phone number', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"Rb 021 555 0100"}', 'phone number'), ('a phone number with its country', '{"address":"1 Rbno Street","suburb":"Rbvale","method":"Ring +64 (21) 555-010"}', 'phone number'), ('a phone number for a price', '{"address":"1 Rbno Street","suburb":"Rbvale","price":"Call 03 555 0100"}', 'phone number'), ('a phone number for an address', '{"address":"021 555 0100 Rbno Street","suburb":"Rbvale"}', 'phone number'),
      ('a web address with no www', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"rbno-realty.co.nz"}', 'link or an email'), ('another', '{"address":"1 Rbno Street","suburb":"Rbvale","method":"see rbno.com"}', 'link or an email'),
      ('a long address', '{"address":"1 Rbno Street xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx","suburb":"Rbvale"}', 'too long'), ('a long agency', '{"address":"1 Rbno Street","suburb":"Rbvale","agency":"yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy"}', 'too long'), ('words for an address', '{"address":"Three keen buyers missed out on the last one","suburb":"Rbvale"}', 'house number or lot'), ('words with a number', '{"address":"3 keen buyers who missed out","suburb":"Rbvale"}', 'house number or lot'),
      ('a number for a word', '{"address":"1 Rbno Street","suburb":"Rbvale","method":7}', 'must be words')) v(l, home, why) loop
    begin j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-bad-' || md5(r.l), 'received_at', (now() - interval '30 days')::text, 'homes', jsonb_build_array('{"address":"2 Rbgood Street","suburb":"Rbvale"}'::jsonb, r.home::jsonb)));
    exception when others then j := jsonb_build_object('failed', sqlerrm); end;
    if coalesce(( j @> '{"unread":1}' and (j->>'new')::int + (j->>'known')::int = 1 and jsonb_array_length(j->'refused') = 1 and j->'refused'->0->>'n' = '2' and j->'refused'->0->>'why' like '%' || r.why || '%' and j->'refused'->0->>'why' !~ 'Rbno'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(r.l || ': only that home is left out: ' || j::text); end if; end loop;
  if coalesce(( (select count(*) = 1 from public.for_sale_homes where address ~ '^2 Rbgood') and not exists (select 1 from public.for_sale_homes where address ~ 'Rbno|^021|buyers')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the good one was filed once, and no bad one'); end if;
  if coalesce(( public.listing_short(now() - interval '1 minute') @> '[{"said":null,"listed":1,"missing":1,"unread":1}]' and (select count(*) > 0 from public.claude_filings where words like '%. 1 couldn''t be read')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an email with one that couldn''t be read says so'); end if;
  begin execute  format('select public.claude_listings(%L)', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-bad', 'received_at', t0::text, 'homes', '[{"suburb":"Rbvale"}]'::jsonb)); bad := bad || E'\n' || upper('none that can be kept: nothing filed') || ' WAS ALLOWED'; exception when others then if position('Home 1: It has no address' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('none that can be kept: nothing filed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  for r in select * from (values ('1 Rbok Street'), ('Flat 2, 1 Rbok Street'), ('Lot 4 Rbok Road'), ('Rbok Valley Road'), ('3 The Rboktagon'), ('12-14 Rbok St'), ('1 St.Rbok Street')) v(a) loop if coalesce(( public.listing_is_place(r.a)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an address: ' || r.a); end if; end loop;
  for r in select * from (values ('Deadline sale closing'), ('Enquiries over $595,000'), ('Asking price $1,250,000'), ('1250000')) v(a) loop if coalesce(( public.listing_line(jsonb_build_object('price', r.a), 'price', 100) = r.a), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a price line: ' || r.a); end if; end loop;
  for r in select * from (values ('no site', '{"email_id":"rb-x","received_at":"2026-12-01T08:00:00+13:00","homes":[{"address":"1 Rbno Street","suburb":"Rbvale"}]}', 'which site'), ('no email id', '{"site":"trademe","received_at":"2026-12-01T08:00:00+13:00","homes":[]}', 'own id'), ('no time zone', '{"site":"trademe","email_id":"rb-x","received_at":"2026-12-01 08:00","homes":[]}', 'time zone'),
      ('a date that isn''t real', '{"site":"trademe","email_id":"rb-x","received_at":"2026-13-41T08:00:00Z","homes":[]}', 'real date'), ('no homes', '{"site":"trademe","email_id":"rb-x","received_at":"' || to_char(now(), 'YYYY-MM-DD') || 'T00:00:00Z","homes":[]}', 'no homes'), ('something else', '{"site":"trademe","email_id":"rb-x","received_at":"2026-12-01T08:00:00Z","homes":[],"to":"rb"}', 'are taken')) v(l, p, why) loop
    begin execute  format('select public.claude_listings(%L)', r.p); bad := bad || E'\n' || upper(r.l) || ' WAS ALLOWED'; exception when others then if position(r.why in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(r.l) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; end loop;
  if coalesce(( n0 + 1 = (select count(*) from public.for_sale_homes) and not exists (select 1 from public.listing_alerts where email_id in ('rb-mail-bad', 'rb-x'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nothing of any was kept'); end if;

  delete from public.claude_filings where words like '%couldn''t be read'; update public.listing_alerts set undone_at = now() where email_id ~ '^rb-bad-';   -- so what follows counts only its own

  -- ── the link alone joins nothing ──
  declare m1 jsonb; lk text := 'https://www.realestate.co.nz/4300001/residential/sale/x'; begin
  m1 := jsonb_build_object('site', 'realestate', 'received_at', (now() - interval '30 minutes')::text);
  j := public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-lk-1', 'homes', jsonb_build_array(jsonb_build_object('address', '60 Rblink Street', 'suburb', 'Rbvale', 'link', lk), jsonb_build_object('address', '62 Rblink Street', 'suburb', 'Rbvale', 'link', lk), jsonb_build_object('address', '60 Rblink St', 'suburb', 'Rbvale', 'link', lk))));
  if coalesce(( j @> '{"new":2,"known":0,"twice":1,"unread":0}' and (select count(*) = 2 from public.for_sale_homes where address ~ 'Rblink')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one link on two addresses is two homes, and the one said twice is told'); end if;
  update public.for_sale_homes set address = '66 Rblink Street', field_sources = field_sources || '{"address":{"source":"tim","corrected":true}}' where address = '62 Rblink Street';
  j := public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-lk-2', 'homes', jsonb_build_array(jsonb_build_object('address', '62 Rblink Street', 'suburb', 'Rbvale', 'link', lk))));
  if coalesce(( j @> '{"new":0,"known":1}' and not exists (select 1 from public.for_sale_homes where address = '62 Rblink Street')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his corrected address is still that advert''s'); end if;
  j := public.claude_listings(m1 || '{"email_id":"rb-lk-3","homes":[{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300005/a"},{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300006/b"}]}');
  if coalesce(( j @> '{"new":2,"twice":0}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two with no number on one road are two'); end if;
  j := public.claude_listings(m1 || '{"email_id":"rb-lk-4","homes":[{"address":"Rbroad Road","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300006/b"}]}'); if coalesce(( j @> '{"new":0,"known":1}' and (select string_agg(address, '|' order by address) = 'Rbroad Road|Rbroad Road (B)' from public.for_sale_homes where address ~ '^Rbroad Road')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the same one again is that one'); end if;

  -- ── both emails taken back, either way round ──
  for i in 1 .. 2 loop
    nm := (80 + i) || ' Rbboth Street'; f1 := (public.claude_listings(m1 || jsonb_build_object('email_id', 'rb-two-a' || i, 'homes', jsonb_build_array(jsonb_build_object('address', nm, 'suburb', 'Rbvale'))))->>'id')::uuid;
    f2 := (public.claude_listings(m1 || jsonb_build_object('site', 'trademe', 'email_id', 'rb-two-b' || i, 'homes', jsonb_build_array(jsonb_build_object('address', nm, 'suburb', 'Rbvale'))))->>'id')::uuid;
    perform set_config('request.jwt.claims', agent, true);
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end); if coalesce(( (select status = 'for_sale' from public.for_sale_homes where address = nm)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one taken back: the other still has it ' || i); end if;
    perform public.agent_claude_undo(case i when 1 then f2 else f1 end); if coalesce(( (select status = 'withdrawn' from public.for_sale_homes where address = nm)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('both taken back: it is off ' || i); end if;
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end, true); if coalesce(( (select status = 'for_sale' from public.for_sale_homes where address = nm)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('either put back: it is on ' || i); end if;
    perform public.agent_claude_undo(case i when 1 then f1 else f2 end); perform set_config('request.jwt.claims', claude, true);
  end loop;

  -- ── one offered for an appraisal and not ticked ──
  insert into public.appraisal_views (title, address, prepared_for, status, prepared_on) values ('RB', '1 Rboffer Street', 'Rb', 'draft', td) returning id into x;
  insert into public.for_sale_homes (address, suburb, status, offered_for, source) values ('5 Rboffer Street', 'Rbvale', 'offered', x, 'relab') returning id into w;
  j := public.claude_listings(m1 || '{"email_id":"rb-off-1","homes":[{"address":"5 Rboffer Street","suburb":"Rbvale","beds":4}]}');
  if coalesce(( j @> '{"known":1}' and (select status = 'offered' and offered_for = x and bedrooms is null from public.for_sale_homes where id = w) and public.listing_followed(w)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it stays offered, for that appraisal, and the sighting is kept'); end if;
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(( (select q->>'days' = '0' from jsonb_array_elements(public.agent_listings('{"tab":"market","suburb":"Rbvale"}')->'rows') q where q->>'id' = w::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and it is on the market on his listings'); end if;

  -- ── came off, and the same site says it again ──
  perform set_config('request.jwt.claims', claude, true); perform public.claude_listings(m1 || '{"email_id":"rb-ag-1","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); w := (select id from public.for_sale_homes where address = '6 Rbagain Street');
  perform set_config('request.jwt.claims', agent, true); perform public.agent_listing_answer(w, 'off'); update public.for_sale_homes set field_sources = jsonb_set(field_sources, '{withdrawn,at}', to_jsonb(now() - interval '10 days')) where id = w; perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-2","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); if coalesce(( j @> '{"new":0,"known":1}' and (select status = 'withdrawn' from public.for_sale_homes where id = w)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('within two weeks with no link: still came off'); end if;
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-3","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300009/n"}]}'); if coalesce(( j @> '{"new":1}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new link is a new listing'); end if;
  update public.for_sale_homes set status = 'withdrawn' where address = '6 Rbagain Street'; update public.for_sale_homes set field_sources = field_sources || jsonb_build_object('withdrawn', jsonb_build_object('source', 'tim', 'at', now() - interval '15 days')) where address = '6 Rbagain Street';
  j := public.claude_listings(m1 || '{"email_id":"rb-ag-4","homes":[{"address":"6 Rbagain Street","suburb":"Rbvale"}]}'); if coalesce(( j @> '{"new":1}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and after two weeks, without one'); end if;

  -- ── the same number and street, two suburbs ──
  perform public.claude_listings(m1 || '{"email_id":"rb-sub-1","homes":[{"address":"8 Rbedge Street","suburb":"Rbvale","link":"https://www.realestate.co.nz/4300020/e"}]}'); perform public.claude_listings(m1 || '{"site":"trademe","email_id":"rb-sub-2","homes":[{"address":"8 Rbedge Street","suburb":"Rbhill"},{"address":"9 Rbedge Street","suburb":"Rbhill"}]}');
  select id into h1 from public.for_sale_homes where address = '8 Rbedge Street' and suburb = 'Rbvale'; select id into h2 from public.for_sale_homes where address = '8 Rbedge Street' and suburb = 'Rbhill'; select id into h3 from public.for_sale_homes where address = '9 Rbedge Street';
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(( public.agent_listing(h1)->'maybe' = jsonb_build_array(jsonb_build_object('id', h2, 'address', '8 Rbedge Street', 'suburb', 'Rbhill')) and public.agent_listing(h3)->'maybe' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the page asks if they are one'); end if;
  begin execute  format('select public.agent_listing_same(%L, %L)', h1, h3); bad := bad || E'\n' || upper('another number is never the same home') || ' WAS ALLOWED'; exception when others then if position('same number and street' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another number is never the same home') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_listing_same(h1, h2); if coalesce(( j->'maybe' = '[]' and jsonb_array_length(j->'sites') = 2 and (select status = 'withdrawn' from public.for_sale_homes where id = h2) and public.agent_listing_same(h1, h2)->>'id' = h1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one home, on both sites'); end if;
  perform set_config('request.jwt.claims', claude, true); j := public.claude_listings(m1 || '{"site":"trademe","email_id":"rb-sub-3","homes":[{"address":"8 Rbedge Street","suburb":"Rbhill"}]}');
  if coalesce(( j @> '{"new":0,"known":1}' and exists (select 1 from public.listing_sightings s join public.listing_alerts a on a.id = s.alert_id where s.home_id = h1 and a.email_id = 'rb-sub-3')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the next email to say it the other way is that home'); end if;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_listing_same(h1, h2, true); if coalesce(( jsonb_array_length(j->'maybe') = 1 and (select status = 'for_sale' from public.for_sale_homes where id = h2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undone: two again'); end if;
  end;
  update public.listing_alerts set undone_at = now() where email_id ~ '^rb-(lk|two|off|ag|sub)-'; update public.for_sale_homes set status = 'withdrawn', offered_for = null where address ~ 'Rb(link|road|both|offer|again|edge|good)'; delete from public.appraisal_views where address = '1 Rboffer Street';
  delete from public.claude_filings where made->>'alert' in (select id::text from public.listing_alerts where email_id ~ '^rb-(lk|two|off|ag|sub)-'); perform set_config('request.jwt.claims', claude, true);
  select id into h1 from public.for_sale_homes where address = '40 Rbell Street'; select id into h2 from public.for_sale_homes where address = '7 Rbayle Road'; select id into h3 from public.for_sale_homes where address = '9 Rbcroft Street';
  f1 := (select id from public.claude_filings where made->>'alert' = a1::text); f2 := (select id from public.claude_filings where made->>'alert' = a2::text);

  -- ── through Claude's own way in, and its undo ──
  select id into cn from public.claude_connections where on_at is not null and off_at is null; if cn is null then insert into public.claude_connections (approved_by, on_at) values ('rb-agent@example.com', now()) returning id into cn; end if;
  update public.claude_connections set hour_at = now(), reads = 0, writes = 0 where id = cn; insert into public.claude_passes (connection_id, kind, print, ends_at) values (cn, 'access', pr, now() + interval '1 hour');
  insert into public.crm_contacts (display_name) values ('Rb Noteperson') returning id into w;
  j := public.claude_do(pr, 'add_note', jsonb_build_object('about', jsonb_build_array('person:' || w), 'words', 'Rb a note of Tim''s'));
  j2 := public.claude_do(pr, 'add_listings', jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-3', 'received_at', now()::text, 'said', '1', 'homes', '[{"address":"12 Rbundo Street","suburb":"Maori Hill"},{"address":"14 Rbundo Street","suburb":"Maori Hill"}]'::jsonb));
  if coalesce(( j2->'ok' @> '{"new":2,"missing":0}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('filed through claude_do'); end if; x := (j2->'ok'->>'id')::uuid;
  if coalesce(( public.claude_do(pr, 'add_listings', '{"site":"x"}')->>'words' like 'Say which site%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a refusal is in words'); end if;
  if coalesce(( public.claude_do(pr, 'undo', '{}')->'ok'->>'words' like 'Rb a note%' and (select state = 'in' from public.claude_filings where id = x)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undo that (no id) is the note, never the morning''s listings'); end if;
  perform set_config('request.jwt.claims', agent, true); w := (select id from public.for_sale_homes where address = '14 Rbundo Street'); perform public.agent_for_sale_save(w, '{"note":"Rb drove past"}');
  perform set_config('request.jwt.claims', claude, true); j := public.claude_do(pr, 'undo', jsonb_build_object('id', x));
  if coalesce(( j->'ok'->>'state' = 'undone' and (select status = 'withdrawn' and field_sources->'withdrawn'->>'why' = 'removed' from public.for_sale_homes where address = '12 Rbundo Street') and (select status = 'for_sale' from public.for_sale_homes where id = w) and (select undone_at is not null from public.listing_alerts where email_id = 'rb-mail-3')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undone by its id: the one he touched stays'); end if;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_claude_undo(x, true);
  if coalesce(( j->>'state' = 'in' and (select status = 'for_sale' and not field_sources ? 'withdrawn' from public.for_sale_homes where address = '12 Rbundo Street') and (select undone_at is null from public.listing_alerts where email_id = 'rb-mail-3') and not exists (select 1 from public.claude_filings where id = x and made ? 'gone')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put back'); end if;
  perform public.agent_claude_undo(x); perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-3', 'received_at', now()::text, 'homes', '[{"address":"12 Rbundo Street","suburb":"Maori Hill"}]'::jsonb));
  if coalesce(( j @> '{"new":1}' and (select count(*) = 2 from public.for_sale_homes where address = '12 Rbundo Street')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an undone email can be filed again'); end if;
  perform set_config('request.jwt.claims', agent, true);
  begin execute  format('select public.agent_claude_undo(%L, true)', x); bad := bad || E'\n' || upper('and then the first can''t go back') || ' WAS ALLOWED'; exception when others then if position('filed again since' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and then the first can''t go back') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── Home ──
  update public.listing_settings set looked_at = now() - interval '1 minute' where id;   -- everything here happens at one moment
  j := public.agent_listings_home();
  if coalesce(( (j->>'mine_n')::int = 4 and (j->>'rest_n')::int = 1 and jsonb_array_length(j->'mine') = 4 and j->'short' @> '[{"site":"realestate","said":5,"listed":3,"missing":2}]' and jsonb_array_length(j->'short') = 1 and j->'run' = 'null'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('new in his suburbs, the rest counted, what is missing'); end if;
  update public.listing_settings set looked_at = now() + interval '1 second' where id;
  j := public.agent_listings_home(); if coalesce(( j->'mine' = '[]' and j->'mine_n' = '0' and j->'rest_n' = '0' and j->'short' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('he has looked: nothing new'); end if;
  perform public.agent_listings_looked(); if coalesce(( (select looked_at = now() from public.listing_settings)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('looked now'); end if;
  if coalesce(( public.agent_listing_suburbs(array['st clair', 'Saint clair', ' ', 'Rbvale']) in ('["Saint clair", "Rbvale"]', '["Saint Clair", "Rbvale"]')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his list of suburbs, spelt the portal''s way, once each'); end if;
  begin execute  $q$select public.agent_listing_suburbs(array['12 Rb'])$q$; bad := bad || E'\n' || upper('a suburb that isn''t one') || ' WAS ALLOWED'; exception when others then if position('suburbs only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a suburb that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.agent_listing_suburbs(array['Maori Hill', 'Saint Clair']);
  -- ── the list ──
  j := public.agent_listings('{"tab":"new"}'); if coalesce(( (j->>'total')::int = 5 and j->'rows'->4->>'address' = '9 Rbcroft Street' and j->'suburbs'->0->>'mine' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('new, his suburbs first'); end if;
  j := public.agent_listings('{"tab":"market","suburb":"St Clair"}'); if coalesce(( j->'total' = '1' and j->'rows'->0->>'address' = '7 Rbayle Road'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by suburb'); end if;
  j := public.agent_listings('{"tab":"market","agency":"RB harbour realty"}'); if coalesce(( j->'total' = '1' and j->'rows'->0->>'id' = h1::text and j->'agencies' @> '[{"name":"Rb Harbour Realty","n":1}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by agency'); end if;
  begin execute  $q$select public.agent_listings('{"tab":"x"}')$q$; bad := bad || E'\n' || upper('a tab that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Choose' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tab that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── by hand, through the same engine ──
  j := public.agent_listing_add('{"address":"3 Rbhand Street","suburb":"Maori Hill","agency":"Rb Southern Homes","method":"By negotiation"}');
  if coalesce(( j->'known' = 'false' and j->>'status' = 'for_sale' and j->'sites'->0->>'site' = 'hand' and (select source = 'tim' from public.for_sale_homes where id = (j->>'id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by hand'); end if;
  if coalesce(( public.agent_listing_add('{"address":"3 Rbhand St, Maori Hill","suburb":"Maori Hill"}') @> jsonb_build_object('known', true, 'id', j->>'id')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by hand again: the same home'); end if;
  begin execute  $q$select public.agent_listing_add('{"address":"3 Rbhand Street","suburb":"Maori Hill","link":"x"}')$q$; bad := bad || E'\n' || upper('by hand with a link') || ' WAS ALLOWED'; exception when others then if position('method only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by hand with a link') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── 12 weeks, and what he says ──
  if coalesce(( public.agent_listings('{"tab":"unsold"}')->'total' = '0'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing to ask yet'); end if;
  update public.for_sale_homes set listed_on = td - 84 where id = h1; update public.for_sale_homes set listed_on = td - 83 where id = h2;
  j := public.agent_listings('{"tab":"unsold"}'); if coalesce(( j->'total' = '1' and j->'rows'->0 @> jsonb_build_object('id', h1, 'ask', true, 'off', false, 'days', 84) and public.agent_listings_home()->'unsold' = '{"ask":1,"off":0}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('84 days asks, 83 doesn''t'); end if;
  if coalesce(( (public.for_sale_rows_json(array[h1])->0->>'ask')::boolean = false and not exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"q":"rbell"}')->'rows') q where (q->>'ask')::boolean)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his other list never asks it too'); end if;
  perform public.agent_listing_answer(h1, 'still'); if coalesce(( (public.agent_listings('{"tab":"unsold"}')->'rows'->0->>'ask')::boolean = false and public.agent_listings_home()->'unsold' = '{"ask":0,"off":0}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('still for sale: not asked again for 84 days'); end if;
  j := public.agent_listing_answer(h1, 'off'); if coalesce(( j->>'status' = 'withdrawn' and j->>'off_on' = td::text and j->'days' = 'null' and public.agent_listings('{"tab":"unsold"}')->'rows'->0 @> '{"off":true,"out":false}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('came off'); end if;
  perform public.agent_listing_answer(h1, 'not_now'); if coalesce(( public.agent_listings('{"tab":"unsold"}')->'total' = '0'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not now: put away'); end if;
  perform public.agent_listing_answer(h1, 'back'); if coalesce(( public.agent_listings('{"tab":"unsold"}')->'total' = '1' and (select status = 'withdrawn' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undo of not now'); end if;
  perform public.agent_listing_answer(h1, 'back'); if coalesce(( (select status = 'for_sale' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undo of came off'); end if;
  perform public.agent_listing_answer(h1, 'sold'); if coalesce(( (select status = 'sold' and sale_id is null from public.for_sale_homes where id = h1) and public.agent_listings('{"tab":"unsold"}')->'total' = '0'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sold: off every list, no sale tied'); end if;
  perform public.agent_listing_answer(h1, 'back'); if coalesce(( (select status = 'for_sale' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undo of sold'); end if;
  begin execute  format('select public.agent_listing_answer(%L, ''gone'')', h1); bad := bad || E'\n' || upper('an answer that isn''t one') || ' WAS ALLOWED'; exception when others then if position('Choose one' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an answer that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_listing_answer(%L, ''not_now'')', h1); bad := bad || E'\n' || upper('not now for one that is on the market') || ' WAS ALLOWED'; exception when others then if position('came off can wait' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not now for one that is on the market') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.for_sale_homes set created_at = now() - interval '100 days' where id = h1;
  -- came off, then seen again: an old advert is not a new listing, a new one is
  perform public.agent_listing_answer(h1, 'off'); update public.for_sale_homes set field_sources = jsonb_set(field_sources, '{withdrawn,at}', to_jsonb(now() - interval '40 days')) where id = h1;
  perform set_config('request.jwt.claims', claude, true);
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-4', 'received_at', now()::text, 'homes', '[{"address":"40 Rbell Street","suburb":"Maori Hill","link":"https://www.realestate.co.nz/4200001/residential/sale/40-rbell-street"}]'::jsonb));
  if coalesce(( j @> '{"new":0,"known":1}' and (select status = 'withdrawn' from public.for_sale_homes where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same advert again: still came off'); end if;
  j := public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-5', 'received_at', now()::text, 'homes', '[{"address":"40 Rbell Street","suburb":"Maori Hill","link":"https://www.realestate.co.nz/4299999/residential/sale/40-rbell-street"}]'::jsonb));
  if coalesce(( j @> '{"new":1}' and (select count(*) = 1 from public.for_sale_homes where address = '40 Rbell Street' and status = 'for_sale') and not exists (select 1 from public.listing_unsold() q where q.id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fresh advert: a new listing, and the old one stops asking for a visit'); end if;
  perform set_config('request.jwt.claims', agent, true); select id into h1 from public.for_sale_homes where address = '40 Rbell Street' and status = 'for_sale';

  -- ── his For-sale list and the appraisal's panel ──
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"from":"mine"}')->'rows') q where q->>'address' ~ '^9 Rbcroft') and exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{"from":"alert"}')->'rows') q where q->>'address' ~ '^9 Rbcroft') and exists (select 1 from jsonb_array_elements(public.agent_for_sale_list('{}')->'rows') q where q->>'address' ~ '^9 Rbcroft')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his list can show his own, or the alerts'''); end if;
  insert into public.for_sale_homes (address, suburb, source) values ('21 Rbmine Road', 'Maori Hill', 'tim'), ('22 Rbfar Road', 'Rbvale', 'tim');
  insert into public.appraisal_views (title, address, prepared_for, status, prepared_on, setup) values ('RB', '1 Rbappr Street, Maori Hill', 'Rb', 'draft', td, '{"v":1,"suburb":"Maori Hill"}') returning id into x;
  j := public.agent_for_sale_near(x);
  if coalesce(( (select bool_and(o.near <> 'alert' or o.n > y.m) from (select q.o n, q.v->>'near' near from jsonb_array_elements(j->'rows') with ordinality q(v, o)) o, (select max(q.o) m from jsonb_array_elements(j->'rows') with ordinality q(v, o) where q.v->>'near' <> 'alert') y)
    and exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '40 Rbell Street' and q->>'near' = 'alert') and exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '22 Rbfar Road') and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '9 Rbcroft Street')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the panel: his own first, an alert''s near ones last, far ones not at all'); end if;
  perform public.agent_for_sale_request(x, array['9 Rbcroft Street, Rbvale']); if coalesce(( (select source = 'tim' from public.for_sale_homes where id = h3) and exists (select 1 from jsonb_array_elements(public.agent_for_sale_near(x)->'rows') q where q->>'address' = '9 Rbcroft Street' and q->>'near' = 'other')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('asked for by name, it is his'); end if;
  j := public.agent_for_sale_offer(x, '{"format":"mre.comps/1","source":"relab","gathered_at":"2026-12-20T00:00:00Z","comps":[{"status":"listed","address":"7 Rbayle Road","suburb":"Saint Clair","floor_m2":90}]}');
  if coalesce(( (select source = 'relab' and floor_m2 = 90 and price = 650000 from public.for_sale_homes where id = h2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('in a pack, it is his'); end if;

  -- ══ do not contact: every mark, one at a time. Each door has its own, and the answer says out and nothing of why ══
  update public.for_sale_homes set status = 'withdrawn' where address = '40A Rbell Street';
  d := array(select g.g || ' Rbell Street' from generate_series(1, 44) g(g)) || array['50A Rbell Street', '51 Rbell Street'];
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.agent_door_marks(h1, d)) q where (q->>'out')::boolean) and (select string_agg(q->>'a', '|') = '40 Rbell Street' from jsonb_array_elements(public.agent_door_marks(h1, d)) q where (q->>'listed')::boolean)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody marked: nobody out, and the listed home is'); end if;
  perform set_config('app.lead_make', 'on', true);   -- homes with no file, as a lead makes them
  -- 1 a stop on the address, spelt another way, in another suburb
  insert into public.outreach_stops (names, folds, address, addr_key, asked_on, created_by) values ('Rb Aone', array['rb aone'], '1 Rbell St, Roslyn', public.sales_addr_key('1 Rbell St', 'Roslyn'), td, 'rb');
  -- 2 a stop with only its key
  insert into public.outreach_stops (names, folds, address, addr_key, asked_on, created_by) values ('Rb Atwo', array['rb atwo'], '', public.sales_addr_key('2 Rbell Street', 'Maori Hill'), td, 'rb');
  -- 3 the owner is marked do not contact, 4 has died, 5 a tenant
  for i, nm in select * from (values (3, 'do_not_contact'), (4, 'deceased'), (5, 'do_not_contact')) v loop
    insert into public.properties (address, profile_only) values (i || ' Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, first_name, last_name) values ('Rbo' || i || ' Rbsur' || i, 'Rbo' || i, 'Rbsur' || i) returning id into c;
    insert into public.crm_property_links (contact_id, property_id, role) values (c, x, case i when 5 then 'tenant' else 'owner' end); update public.crm_contacts set status = nm where id = c; end loop;
  -- 6 marked by name only, and somebody of that name is the owner on the title
  insert into public.properties (address, profile_only, owners_on_title) values ('6 Rbell Street, Maori Hill', true, 'Quilla Rbsix and Tom Rbsix'); insert into public.outreach_stops (names, folds, name_words, asked_on, created_by) values ('Quilla Rbsix', array['quilla rbsix'], array['quilla', 'rbsix'], td, 'rb');
  -- 7 a person on the home's file, with a marked record of the same name somewhere else
  insert into public.properties (address) values ('7 Rbell Street, Maori Hill') returning id into x; insert into public.property_people (property_id, legal_name) values (x, 'Zedda Rbseven'); insert into public.crm_contacts (display_name, status) values ('Zedda Rbseven', 'do_not_contact');
  -- 8 a letter filed there that is held
  insert into public.outreach_batches (batch_key, name, kind, suburb, created_by) values ('rb-batch-1', 'RB letters', 'letter', 'Maori Hill', 'rb') returning id into w;
  insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, flags) values (w, 1, '8 Rbell Street', 'Maori Hill', public.sales_addr_key('8 Rbell Street', 'Maori Hill'), '[{"code":"maybe"}]');
  -- 9 LockedOn's marked row, waiting in To check, by address
  insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('client', 'rb-9', '{"dnc":"true","address":"9 Rbell Street, Maori Hill","name":"Rb Nine"}', now(), 'check', 'file');
  -- 10 the same, tied to the home
  insert into public.properties (address, profile_only) values ('10 Rbell Street, Maori Hill', true) returning id into x; insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came, property_id) values ('client', 'rb-10', '{"dnc":"true"}', now(), 'check', 'file', x);
  -- 11 LockedOn's mark on its owner, still being asked about
  insert into public.properties (address, profile_only) values ('11 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name) values ('Rbel Rbeleven') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner'); insert into public.lockedon_records (kind, lockedon_id, said_at, state, came, contact_id) values ('mark', c::text, now(), 'check', 'file', c);
  -- 12 a person with a stop, whom he met at that door
  insert into public.crm_contacts (display_name) values ('Rbtw Rbtwelve') returning id into c; insert into public.outreach_stops (names, folds, contact_id, asked_on, created_by) values ('Rb Another Spelling', array['rb another spelling'], c, td, 'rb');
  insert into public.crm_communications (channel, direction, occurred_at, subject, source, client_key, met) values ('door_knock', 'out', now() - interval '60 days', 'Met', 'portal', 'rb-met-key-12', '{"place":"12 Rbell Street, Maori Hill"}') returning id into x; insert into public.crm_communication_links (communication_id, contact_id) values (x, c);
  -- 13 a flat at the building; 36A where 36A isn't a door of its own here; 20 in a range; 41, its number written by a hyphen
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) select 'Rb ' || q, array['rb ' || lower(q)], q, td, 'rb' from unnest(array['2/13 Rbell Street, Maori Hill', '36A Rbell Street, Maori Hill', '18–22 Rbell Street, Maori Hill', 'Flat 1, 41 Rbell Street, Maori Hill', '42 Rbell Street Maori Hill', '50 Rbell Street', '50A Rbell Street']) q;
  -- a marked owner who moved out, and one of a lead
  insert into public.properties (address, profile_only) values ('43 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rbmo Rbmoved', 'do_not_contact') returning id into c; insert into public.crm_property_links (contact_id, property_id, role, is_current) values (c, x, 'owner', false);
  insert into public.properties (address, profile_only) values ('44 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rble Rblead', 'do_not_contact') returning id into c; insert into public.leads (kind, property_id, contact_id) values ('seller', x, c);
  -- and ones that don't count: lifted; another street of a like name; he said "Different person"
  insert into public.outreach_stops (names, folds, address, asked_on, created_by, lifted_at, lifted_by) values ('Rb Lifted', array['rb lifted'], '30 Rbell Street', td, 'rb', now(), 'rb'); insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Elsewhere', array['rb elsewhere'], '31 Rbellevue Street', td, 'rb'), ('Rb Elsewhere', array['rb elsewheree'], '31 Rbell Road', td, 'rb');
  insert into public.outreach_stops (names, folds, name_words, asked_on, created_by) values ('Same Rbname', array['same rbname'], array['same', 'rbname'], td, 'rb') returning id into st;
  insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, folds, name_words, delivered_on, flags) values (w, 2, '32 Rbell Street', 'Maori Hill', public.sales_addr_key('32 Rbell Street', 'Maori Hill'), array['same rbname'], array['same', 'rbname'], td - 70, jsonb_build_array(jsonb_build_object('code', 'maybe', 'stop', st, 'ok', true))),
    (w, 3, '33 Rbell Street', 'Maori Hill', public.sales_addr_key('33 Rbell Street', 'Maori Hill'), array['same rbname'], array['same', 'rbname'], td - 70, '[]');
  j := public.agent_door_marks(h1, d); select string_agg(split_part(q->>'a', ' ', 1), ',' order by o) into outs from jsonb_array_elements(j) with ordinality q(q, o) where (q->>'out')::boolean;
  if coalesce(( outs = '1,2,3,4,5,6,7,8,9,10,11,12,13,18,19,20,21,22,33,36,41,42,44,50A'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every mark leaves its door out, and no other door: ' || coalesce(outs, 'none')); end if;
  if coalesce(( not exists (select 1 from jsonb_array_elements(j) q where (q->>'out')::boolean and (select count(*) from jsonb_object_keys(q)) <> 2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it never says why'); end if;
  if coalesce(( j->42->>'out' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that moved out is not that door''s, unless their name is on it'); end if;
  -- 36 with 36A a door of its own: the mark is only 36A's
  j := public.agent_door_marks(h1, array['36 Rbell Street', '36A Rbell Street', '36B Rbell Street']); if coalesce(( j->0->>'out' = 'false' and j->1->>'out' = 'true' and j->2->>'out' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('36A''s mark is 36A''s when it is a door here'); end if;
  j := public.agent_door_marks(h1, array['36B Rbell Street']); if coalesce(( j->0->>'out' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and every door of that number''s when it isn''t'); end if;

  j := public.agent_door_marks(h1, array['16-20 Rbell Street', '14-16 Rbell Street']); if coalesce(( j->0->>'out' = 'true' and j->1->>'out' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a door that is a range has every number in it'); end if;

  -- ── what he knows ──
  insert into public.properties (address, profile_only) values ('34 Rbell Street, Maori Hill', true) returning id into x; insert into public.crm_contacts (display_name, first_name) values ('Patty Rbmet', 'Patty') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner');
  insert into public.crm_communications (channel, direction, occurred_at, subject, source, client_key, met) values ('door_knock', 'out', now() - interval '60 days', 'Met', 'portal', 'rb-met-key-34', '{"place":"34 Rbell Street, Maori Hill"}') returning id into w; insert into public.crm_communication_links (communication_id, contact_id, property_id) values (w, c, x);
  j := public.agent_door_marks(h1, array['34 Rbell Street', '32 Rbell Street', '35 Rbell Street']);
  if coalesce(( j->0->'know' @> '[{"what":"met","name":"Patty Rbmet"}]' and jsonb_array_length(j->0->'know') = 1 and j->1->'know' = jsonb_build_array(jsonb_build_object('what', 'letter', 'on', td - 70)) and j->2->'know' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('met, letter, nothing'); end if;
  begin execute  format('select public.agent_door_marks(%L, %L)', h1, array(select g.g || ' Rbell Street' from generate_series(1, 61) g(g))); bad := bad || E'\n' || upper('more doors than a street side') || ' WAS ALLOWED'; exception when others then if position('Too many' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('more doors than a street side') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.agent_door_marks(h1, array['Rbell Street', '30 x 35 Rbell Street', 'Corner of 35 Rbell Street and Rbother Road', '35'])) q where q->>'out' <> 'true') and public.agent_door_marks(h1, array['35 Rbell Street'])->0->>'out' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a door that can''t be read for certain is out'); end if;

  -- ══ every way a door is written, each on a street of its own: on a stop, on a held letter, as the home of somebody marked, and on a listing (door-spellings.json) ══
  declare sp jsonb := $q$[["14 Rvtest Street, Kenmure","14"],["14a Rvtest St","14A"],["14 A Rvtest Street","14A"],["2/14 Rvtest Street","14"],["Flat 2, 14B Rvtest Street","14B"],["Unit 3 14 Rvtest Street","14"],["14-16 Rvtest Street","14 15 16"],["14 – 16 Rvtest Street","14 15 16"],["14 & 16 Rvtest Street","14 16"],["14 and 16 Rvtest Street","14 16"],["14 to 16 Rvtest Street","14 15 16"],["12,14 Rvtest Street","12 14"],["12, 14, 16 Rvtest Street","12 14 16"],["14A & 14B Rvtest Street","14A 14B"],["14A & B Rvtest Street","14A 14B"],["14A-C Rvtest Street","14A 14B 14C"],["14A-14C Rvtest Street","14A 14B 14C"],["1/14 & 2/14 Rvtest Street","14"],["12 /16 Rvtest Street","12 16"],["12 / 16 Rvtest Street","12 16"],["House 14, Rvtest Street","14"],["2, 14 Rvtest Street","2 14"],["14 1/2 Rvtest Street","14"],["14½ Rvtest Street","14"],["Rvtest Street 14","14"],["Rvtest Street 14, Kenmure","14"],["Rvtest Street, 14","14"],["2/14 - 16 Rvtest Street","14 15 16"],["2/14-16 Rvtest Street","14 15 16"],["Flats 1-3/14 Rvtest Street","14"],["No 14 Rvtest Street","14"],["No. 14 Rvtest Street","14"],["Nos 14 & 16 Rvtest Street","14 16"],["Villa 3, 14 Rvtest Street","14"],["Level 1, 14 Rvtest Street","14"],["Flat B/14 Rvtest Street","14"],["Flat B, 14 Rvtest Street","14"],["Flat B 14 Rvtest Street","14"],["Apt 4/14 Rvtest Street","14"],["Unit 14 Rvtest Street","14"],["Upstairs, 14 Rvtest Street","14"],["between 14 and 16 Rvtest Street","14 15 16"],["14 through 16 Rvtest Street","14 15 16"],["14 + 16 Rvtest Street","14 16"],["14, Rvtest Street, Kenmure","14"],["14 Rvtest Street, Kenmure, Dunedin 9013","14"],["14 Rvtest Terr","14"],["14 Rvtest Cresc","14"],["14 Rvtest Drv","14"],["14 Rvtest Plc","14"],["14 Rvtest Hway","14"],["14 O'Rvtest Street","14"],["14 The Rvtest Esplanade","14"],["Rvtest Street",null],["",null],["14",null],["14, 9013",null],["Lot Rvtest",null]]$q$; wrong text; ds text[]; begin
  if coalesce((
    not exists (select 1 from jsonb_array_elements(sp) v, public.door_read(v->>0) q where coalesce(v->>1, '') <> upper(array_to_string(q.toks, ' ')) or (v->>1 is not null and not q.clean))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('how each is read: ' || coalesce((select string_agg(v->>0 || ' > ' || array_to_string(q.toks, ' '), '; ') from jsonb_array_elements(sp) v, public.door_read(v->>0) q where coalesce(v->>1, '') <> upper(array_to_string(q.toks, ' ')) or (v->>1 is not null and not q.clean)), 'right')); end if;
  for i in 1 .. 4 loop
    for r in select replace(v->>0, 'vtest', 'v' || chr(96 + i) || translate(lpad(o::text, 2, '0'), '0123456789', 'bcdfghjklm') || 'q') a, o from jsonb_array_elements(sp) with ordinality q(v, o) where v->>1 is not null loop
      if i = 1 then insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rvs ' || r.o, array['rvs ' || r.o], r.a, td, 'rb');
      elsif i = 2 then insert into public.outreach_rows (batch_id, walk, address, suburb, addr_key, flags) values ((select id from public.outreach_batches where batch_key = 'rb-batch-1'), 100 + r.o, r.a, '', 'rvs' || r.o, '[{"code":"stop"}]');
      elsif i = 3 then insert into public.properties (address, profile_only) values (r.a, true) returning id into x; insert into public.crm_contacts (display_name, status) values ('Rvp Number' || r.o, 'do_not_contact') returning id into c; insert into public.crm_property_links (contact_id, property_id, role) values (c, x, 'owner');
      else insert into public.for_sale_homes (address, suburb, source) values (r.a, '', 'tim'); end if;
    end loop;
    select array_agg(n || ' ' || t.st order by t.o, n) into ds from (select o, coalesce((regexp_match(replace(v->>0, 'vtest', 'v' || chr(96 + i) || translate(lpad(o::text, 2, '0'), '0123456789', 'bcdfghjklm') || 'q'), '((?:The )?\S*Rv\S+(?: (?:Street|St|Terr|Cresc|Drv|Plc|Hway|Esplanade))?)'))[1], '') st from jsonb_array_elements(sp) with ordinality q(v, o) where v->>1 is not null) t, unnest(array['12', '13', '14', '14A', '14B', '14C', '15', '16', '17']) n;
    ds := array(select replace(q, ',', '') from unnest(ds) with ordinality z(q, o) order by o);
    j := public.door_marks(ds, '');
    select string_agg(g.a || ' > ' || coalesce(g.got, 'none'), '; ') into wrong from (select q.v->>0 a, array_remove(string_to_array(q.v->>1, ' '), '2') want, (select string_agg(split_part(m->>'a', ' ', 1), ' ' order by k) from jsonb_array_elements(j) with ordinality z(m, k) where (k - 1) / 9 + 1 = q.o and case when i < 4 then (m->>'out')::boolean else coalesce((m->>'listed')::boolean, true) end) got from jsonb_array_elements(sp) with ordinality q(v, o) where q.v->>1 is not null) g
      where (select array_agg(t order by t) from unnest(g.want) t) is distinct from (select array_agg(t order by t) from unnest(string_to_array(g.got, ' ')) t);
    if coalesce(( wrong is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('written on a ' || (array['stop', 'letter', 'home', 'listing'])[i] || ', each marks the doors it covers and no other: ' || coalesce(wrong, 'right')); end if;
  end loop; end;
  -- and ones that can't be read cleanly, and a street written its own way
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) select 'Rvl ' || q, array['rvl ' || q], a, td, 'rb' from unnest(array['Corner Rvloose St and Foo Rd, 14', '15 Rvloose', '16 Rvloose Stret', 'Rvloose St, the green one at 17 by the shop', '18 O’Rvhara St', '19 Rv-hyphen Street', '20 Rvtwowords Street', '21 Rv One Word Street', '22 Rvbare', 'Rvold Court, 24 Rvbare']) with ordinality z(a, q);
  j := public.door_marks(array['14 Rvloose Street', '15 Rvloose Street', '16 Rvloose Street', '17 Rvloose Street', '18 ORvhara Street', '19 Rvhyphen Street', '20 Rv Two Words Street', '21 RvOneWord Street', '22 Rvbare Street', '24 Rvbare Street', '23 Rvloose Street', '14 Rvother Street'], '');
  if coalesce(( (select string_agg(q->>'out', ',' order by o) = 'true,true,true,true,true,true,true,true,true,true,false,false' from jsonb_array_elements(j) with ordinality z(q, o))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('any of those leaves its door out: ' || (select string_agg(q->>'a', '; ') from jsonb_array_elements(j) q where q->>'out' = 'true')); end if;
  -- two records of one home, joined: a mark on either address is both doors'
  insert into public.properties (address, profile_only) values ('7 Rvnew Street', true) returning id into x; insert into public.properties (address, profile_only, replaced_by) values ('50 Rvold Street', true, x), ('52 Rvolder Street', true, x);
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rv Joined', array['rv joined'], '50 Rvold Street', td, 'rb'); j := public.door_marks(array['7 Rvnew Street', '52 Rvolder Street', '8 Rvnew Street'], '');
  if coalesce(( j->0->>'out' = 'true' and j->1->>'out' = 'true' and j->2->>'out' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('joined records: the other addresses are marked'); end if;
  -- doors on several streets at once: 36A on one street is no letter of 36 on another
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rv Many', array['rv many'], '36A Rvmany Street', td, 'rb'); if coalesce(( public.door_marks(array['36 Rvmany Street, Rbvale', '36A Rvelse Street, Rbvale'], null)->0->>'out' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('each street by itself'); end if;

  -- ══ a run ══
  select jsonb_build_object('home', h1, 'size', 20, 'key', 'rb-run-key-1', 'doors', jsonb_agg(jsonb_build_object('a', q.g || ' Rbell Street', 'side', 'own', 'flats', case when q.g = 38 then 4 end, 'why', 'x') order by q.o)) into j2 from unnest(array[36, 38, 40, 34, 35, 37]) with ordinality q(g, o);
  j := public.agent_door_run_start(j2); run := (j->>'id')::uuid;
  if coalesce(( j->'already' = 'false' and jsonb_array_length(j->'doors') = 6 and j->'doors'->0->>'out' = 'true' and j->'doors'->2->>'listed' = 'true' and j->'doors'->1->>'flats' = '4' and not exists (select 1 from public.door_runs q, jsonb_array_elements(q.doors) e where q.id = run and e ? 'why')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('started, 36 left out and the home for sale not a door'); end if;
  update public.door_runs set started_at = now() - interval '1 hour' where id = run;   -- everything here happens at one moment
  if coalesce(( (select doors::text !~ 'out|know' from public.door_runs where id = run)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the run keeps no mark'); end if;
  if coalesce(( public.agent_door_run_start(j2) @> jsonb_build_object('id', run, 'already', true) and public.agent_door_run_start(j2 || '{"key":"rb-run-key-2"}') @> jsonb_build_object('id', run, 'already', true)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same key, and another key for that home: the same run'); end if;
  if coalesce(( public.agent_listings_home()->'run'->>'id' = run::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Home says it is unfinished'); end if; if coalesce(( public.agent_listings_home()->'open' @> to_jsonb(array[run]) and jsonb_array_length(public.agent_listings_home()->'open') = (select count(*) from public.door_runs where ended_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and names every run not ended, for a phone to let any other go'); end if;
  -- marked after it started: gone the next time it opens
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Later', array['rb later'], '35 Rbell Street, Maori Hill', td, 'rb');
  if coalesce(( public.agent_door_run(run)->'doors'->4->>'out' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('marked since: out when it opens'); end if;
  j := public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-1', 'run', run, 'door', '38 Rbell Street', 'result', 'nobody', 'at', now() - interval '1 minute')); if coalesce(( j @> '{"already":false,"result":"nobody"}' and j ? 'id'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody home'); end if;
  if coalesce(( public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-1', 'run', run, 'door', '38 Rbell Street', 'result', 'nobody')) @> jsonb_build_object('id', j->>'id', 'already', true)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same tap again'); end if;
  perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-2', 'run', run, 'door', '38 Rbell Street', 'result', 'talked', 'met_key', 'rb-met-later', 'at', now())); perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-3', 'run', run, 'door', '38 Rbell Street', 'result', 'card', 'at', now() - interval '30 seconds'));
  if coalesce(( public.agent_door_run(run)->'doors'->1 @> '{"result":"talked","met":false}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the newest tap is what the door says, whatever order they come in'); end if;
  perform public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-4', 'run', run, 'door', '34 Rbell Street', 'result', 'skip', 'at', now() + interval '3 days')); if coalesce(( (select at = now() from public.door_knocks where client_key = 'rb-tick-key-4')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a phone ahead of time'); end if;
  begin execute  format('select public.agent_door_tick(%L)', jsonb_build_object('key', 'rb-tick-key-5', 'run', run, 'door', '99 Rbell Street', 'result', 'nobody')); bad := bad || E'\n' || upper('a door that isn''t on it') || ' WAS ALLOWED'; exception when others then if position('isn''t on this run' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a door that isn''t on it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_door_tick(%L)', jsonb_build_object('key', 'rb-tick-key-5', 'run', run, 'door', '38 Rbell Street', 'result', 'x')); bad := bad || E'\n' || upper('no such result') || ' WAS ALLOWED'; exception when others then if position('what happened' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no such result') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  'update public.door_knocks set result = ''skip'' where client_key = ''rb-tick-key-1'''; bad := bad || E'\n' || upper('a tap is never changed') || ' WAS ALLOWED'; exception when others then if position('' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tap is never changed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  -- his talk arrives: its meeting, and the lead it made
  insert into public.properties (address, profile_only) values ('38 Rbell Street, Maori Hill', true) returning id into x; insert into public.leads (kind, property_id) values ('seller', x) returning id into w; insert into public.crm_communications (channel, direction, subject, source, client_key, met) values ('door_knock', 'out', 'Met', 'portal', 'rb-met-later', '{"place":"38 Rbell Street, Maori Hill"}') returning id into c; insert into public.crm_communication_links (communication_id, lead_id) values (c, w);
  perform public.agent_door_run_end(run); if coalesce(( (public.agent_door_run_end(run)->>'ok')::boolean and (select ended_at is not null from public.door_runs where id = run) and public.agent_listings_home()->'run' = 'null' and public.agent_listings_home()->'open' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('ended, and ending twice is no harm'); end if;
  if coalesce(( public.agent_door_tick(jsonb_build_object('key', 'rb-tick-key-6', 'run', run, 'door', '37 Rbell Street', 'result', 'nobody')) @> '{"already":false}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a late tap still lands'); end if;
  if coalesce(( public.agent_door_run_start(j2 || '{"key":"rb-run-key-3"}')->>'id' <> run::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another run after it'); end if;
  if coalesce(( public.agent_door_run_start(j2)->>'id' = run::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a run of the same key as an ended one is that one'); end if;
  begin execute  format('select public.agent_door_run_start(%L)', jsonb_build_object('home', h2, 'size', 20, 'key', 'rb-run-key-4', 'doors', '[{"a":"1 Rbell Street"}]'::jsonb)); bad := bad || E'\n' || upper('nobody left to knock') || ' WAS ALLOWED'; exception when others then if position('no doors left' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody left to knock') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.agent_door_run_start(%L)', jsonb_build_object('home', h2, 'size', 25, 'key', 'rb-run-key-4', 'doors', '[{"a":"30 Rbell Street"}]'::jsonb)); bad := bad || E'\n' || upper('a size that isn''t one') || ' WAS ALLOWED'; exception when others then if position('20 or 30' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a size that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(( not exists (select 1 from public.door_runs where home_id = h2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no run left behind by those'); end if;
  -- a door he knocked comes on the market
  perform set_config('request.jwt.claims', claude, true); perform public.claude_listings(jsonb_build_object('site', 'realestate', 'email_id', 'rb-mail-6', 'received_at', (now() + interval '1 hour')::text, 'homes', '[{"address":"37 Rbell Street","suburb":"Maori Hill"},{"address":"39 Rbell Street","suburb":"Maori Hill"}]'::jsonb)); perform set_config('request.jwt.claims', agent, true);
  j := public.agent_door_runs(); if coalesce(( j->'working' = '{"listings":1,"doors":2,"talked":1,"leads":1,"came_on":1}' and j->'runs'->1->>'id' is not null and (select count(*) = 1 from jsonb_array_elements(j->'runs') q where q->>'id' = run::text and q->>'done' = '2' and q->>'talked' = '1')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('is it working'); end if;
  if coalesce(( public.agent_door_run(run)->'doors'->5->>'listed' = 'true'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and it is no door to knock now'); end if;
  -- a marked person's home that came off is never put in front of him as worth a visit
  insert into public.outreach_stops (names, folds, address, asked_on, created_by) values ('Rb Off', array['rb off'], '40 Rbell Street', td, 'rb'); perform public.agent_listing_answer(h1, 'off');
  if coalesce(( public.agent_listings_home()->'unsold'->>'off' = '0'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and Home doesn''t count it'); end if;
  if coalesce(( (select q->>'out' = 'true' from jsonb_array_elements(public.agent_listings('{"tab":"unsold"}')->'rows') q where q->>'id' = h1::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('came off, and marked: out'); end if;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
