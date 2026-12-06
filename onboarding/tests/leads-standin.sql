-- A local PostgreSQL 16 stand-in for migration 059's rollback test (tests/leads-rollback.js). NEVER run on the live project.
-- Run on an empty database, in this order (each with psql -v ON_ERROR_STOP=1 -f):
--   tests/pg-standin.sql, 010, 016 part A (lines 1 to 435), 018, 019, 021 to 026, tests/pg-standin-signatures.sql, 029,
--   tests/pg-standin-agency.sql, 030, tests/lw0-standin-030.sql, 028, 031, then this file, then 058, then the rollback block.
-- What 059 builds on beyond that chain, at its LIVE definition, read with SELECTs on pg_catalog and information_schema on 6 December 2026
-- (nothing was written to the live project):
--   * the person tables made straight on live on 18 November and not in any migration file: crm_relationships, crm_communications,
--     crm_communication_links, crm_tasks (every column, default, NOT NULL, check, key, index, Row Level Security policy, grant and
--     trigger as live);
--   * council_lookups (013, as live) and the council address helpers 059 calls (council_norm, council_same, council_addr_key,
--     council_addr_towns, council_addr_fits, council_lookup_fits; 013's text, which has live's fingerprint);
--   * the address helpers (appraisal_addr_parts, appraisal_addr_match, appraisal_addr_same from 034 and later; sales_addr_fold,
--     sales_key_of, sales_prop_key from 054 and 055), word for word from live;
--   * appraisal_views with its live columns, checks and key (its guards and policies are left out: 059 only adds a trigger to it and
--     the test inserts one row as the owner), and property_notes with its live columns, checks and policies.
-- Known differences, none of which 059 reads or writes: person_find, person_link, profile_record and agent_person_link_resolve here are 028's
-- text (qa_mine, which 059 replaces, has live's fingerprint exactly), which differs
-- from live only by the comment lines inside the bodies (the fingerprints match with comment lines stripped, checked at the end).
set check_function_bodies = off;

create table public.crm_relationships (
  id uuid not null default gen_random_uuid() primary key,
  from_contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  to_contact_id uuid not null references public.crm_contacts(id) on delete cascade,
  relationship text not null, reciprocal text, notes text, started_on date, ended_on date,
  created_at timestamptz not null default now(),
  check (from_contact_id <> to_contact_id),
  unique (from_contact_id, to_contact_id, relationship)
);
create index crm_rel_to_idx on public.crm_relationships (to_contact_id);
create table public.crm_communications (
  id uuid not null default gen_random_uuid() primary key,
  channel text not null check (channel = any (array['email', 'sms', 'call', 'meeting', 'note', 'letter', 'open_home', 'other'])),
  direction text not null default 'in' check (direction = any (array['in', 'out', 'internal'])),
  occurred_at timestamptz not null default now(), subject text, summary text, body text, from_address text,
  to_addresses text[] not null default '{}'::text[], cc_addresses text[] not null default '{}'::text[],
  gmail_message_id text unique, gmail_thread_id text, external_url text, attachments jsonb not null default '[]'::jsonb, source text,
  created_at timestamptz not null default now()
);
create index crm_comm_thread_idx on public.crm_communications (gmail_thread_id);
create index crm_comm_time_idx on public.crm_communications (occurred_at desc);
create table public.crm_communication_links (
  id uuid not null default gen_random_uuid() primary key,
  communication_id uuid not null references public.crm_communications(id) on delete cascade,
  contact_id uuid references public.crm_contacts(id) on delete cascade,
  property_id uuid references public.properties(id) on delete cascade,
  role text not null default 'about' check (role = any (array['from', 'to', 'cc', 'mentioned', 'about'])),
  matched_by text not null default 'manual' check (matched_by = any (array['email', 'phone', 'thread', 'manual', 'ai'])),
  confidence numeric, created_at timestamptz not null default now(),
  check (contact_id is not null or property_id is not null)
);
create unique index crm_cl_unique on public.crm_communication_links (communication_id, coalesce(contact_id, '00000000-0000-0000-0000-000000000000'::uuid), coalesce(property_id, '00000000-0000-0000-0000-000000000000'::uuid), role);
create index crm_cl_contact_idx on public.crm_communication_links (contact_id);
create index crm_cl_property_idx on public.crm_communication_links (property_id);
create table public.crm_tasks (
  id uuid not null default gen_random_uuid() primary key,
  title text not null, notes text, due_at timestamptz, done_at timestamptz,
  contact_id uuid references public.crm_contacts(id) on delete cascade,
  property_id uuid references public.properties(id) on delete cascade,
  communication_id uuid references public.crm_communications(id) on delete set null,
  source text, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index crm_tasks_due_idx on public.crm_tasks (due_at) where done_at is null;
create index crm_tasks_contact_idx on public.crm_tasks (contact_id);
create index crm_tasks_property_idx on public.crm_tasks (property_id);
create trigger crm_tasks_touch before update on public.crm_tasks for each row execute function public.touch_updated();
alter table public.crm_relationships enable row level security;
alter table public.crm_communications enable row level security;
alter table public.crm_communication_links enable row level security;
alter table public.crm_tasks enable row level security;
create policy crm_relationships_agent on public.crm_relationships for all to authenticated using (public.is_agent()) with check (public.is_agent());
create policy crm_communications_agent on public.crm_communications for all to authenticated using (public.is_agent()) with check (public.is_agent());
create policy crm_communication_links_agent on public.crm_communication_links for all to authenticated using (public.is_agent()) with check (public.is_agent());
create policy crm_tasks_agent on public.crm_tasks for all to authenticated using (public.is_agent()) with check (public.is_agent());
grant select, insert, update, delete on public.crm_relationships, public.crm_communications, public.crm_communication_links, public.crm_tasks to anon, authenticated;

create or replace function public.council_norm(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(lower(coalesce(t, '')), '[^a-z0-9]+', ' ', 'g'));
$$;

create table public.council_lookups (
  id uuid primary key default gen_random_uuid(),
  property_id uuid references public.properties(id),
  asked text not null,                                                     -- the address Tim typed or chose
  asked_norm text generated always as (public.council_norm(asked)) stored, -- the same, for the cache
  matched_address text,                                                    -- the address the locator matched (always shown)
  council text,                                                            -- for example 'Dunedin City Council'
  status text not null,                                                    -- ok, weak, choose, choose_unit, not_found, slow, unavailable
  result jsonb not null default '{}'::jsonb,                               -- what fn/property_lookup_core.ts returned
  created_by text not null,
  created_at timestamptz not null default now()
);
create index council_lookups_property_idx on public.council_lookups (property_id, created_at desc);
create index council_lookups_asked_idx on public.council_lookups (asked_norm, created_at desc);
alter table public.council_lookups enable row level security;
create policy cl_agent_read on public.council_lookups for select using (public.is_agent());
revoke all on public.council_lookups from anon;
revoke insert, update, delete, truncate on public.council_lookups from authenticated;
create or replace function public.council_same(p_field text, a text, b text) returns boolean language sql immutable set search_path = public as $$
  select case
    when p_field = 'pLand' and btrim(coalesce(a, '')) ~ '^[0-9]+(\.[0-9]+)?$' and btrim(coalesce(b, '')) ~ '^[0-9]+(\.[0-9]+)?$'
      then round(btrim(a)::numeric) = round(btrim(b)::numeric)
    else regexp_replace(lower(coalesce(a, '')), '[^a-z0-9]', '', 'g') = regexp_replace(lower(coalesce(b, '')), '[^a-z0-9]', '', 'g')
  end;
$$;

-- an address as unit, house number and the first word of the street: "Flat 2, 20 Thames Street" and "2/20 thames st" both give
-- {"unit":"2","number":"20","street":"thames"}; null when it has no house number
create or replace function public.council_addr_key(t text) returns jsonb language sql immutable set search_path = public as $$
  with s as (select regexp_replace(regexp_replace(lower(coalesce(t, '')), '^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+', '\2/'), '[^a-z0-9/ ]+', ' ', 'g') as v),
       m as (select regexp_match((select v from s), '^\s*(?:([0-9]+[a-z]?|[a-z])\s*/\s*)?([0-9]+[a-z]?)\s+([a-z]+)') as g)
  select case when (select g from m) is null then null
    else jsonb_build_object('unit', (select g[1] from m), 'number', (select g[2] from m), 'street', (select g[3] from m)) end;
$$;
-- the towns or suburbs in an address: everything after the first comma, without postcodes ("20 Thames Street, Oamaru 9400" gives
-- {oamaru}; "100 Gladstone Road, Dalmore, Dunedin" gives {dalmore, dunedin}); null when there are none
create or replace function public.council_addr_towns(t text) returns text[] language sql immutable set search_path = public as $$
  select array_agg(x) from (select public.council_norm(regexp_replace(seg, '[0-9]+', '', 'g')) as x
    from unnest((string_to_array(coalesce(t, ''), ','))[2:]) seg) s where x <> '';
$$;
-- does a lookup's address fit the property's: the same house number and street; a shared town or suburb when both name one
-- ("20 High Street, Mosgiel" doesn't fit "20 High Street, Balclutha"); the same unit when both name one; and a property with no
-- unit fits a lookup for a particular unit only when Tim chose that unit in the lookup (p_chosen). An address with no house number
-- (a rural road) fits only when the two are the same apart from punctuation.
create or replace function public.council_addr_fits(p_prop text, p_lookup text, p_chosen boolean default false) returns boolean language sql immutable set search_path = public as $$
  select case
    when public.council_addr_key(p_prop) is null or public.council_addr_key(p_lookup) is null
      then length(public.council_norm(p_prop)) >= 3 and public.council_norm(p_prop) = public.council_norm(p_lookup)
    else (public.council_addr_key(p_prop)->>'number') = (public.council_addr_key(p_lookup)->>'number')
     and (public.council_addr_key(p_prop)->>'street') = (public.council_addr_key(p_lookup)->>'street')
     and (public.council_addr_towns(p_prop) is null or public.council_addr_towns(p_lookup) is null
          or public.council_addr_towns(p_prop) && public.council_addr_towns(p_lookup))
     and case
       when public.council_addr_key(p_lookup)->>'unit' is null then true
       when public.council_addr_key(p_prop)->>'unit' is null then coalesce(p_chosen, false)
       else public.council_addr_key(p_prop)->>'unit' = public.council_addr_key(p_lookup)->>'unit' end
  end;
$$;
create or replace function public.council_lookup_fits(p_prop text, l public.council_lookups) returns boolean language sql immutable set search_path = public as $$
  select public.council_addr_fits(p_prop, l.asked, l.result->>'unit_ref' is not null) or public.council_addr_fits(p_prop, l.matched_address, l.result->>'unit_ref' is not null)
      or public.council_addr_fits(p_prop, l.result->>'unit_address', l.result->>'unit_ref' is not null);
$$;

-- the newest usable lookup for this property (while it still fits both the property's address and the address asked), or for this
-- address and not tied to another property, if under 30 days old

CREATE OR REPLACE FUNCTION public.appraisal_addr_parts(p text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  canon constant jsonb := '{"street":"st","str":"st","saint":"st","road":"rd","avenue":"ave","av":"ave","crescent":"cres","cr":"cres","place":"pl","terrace":"tce","ter":"tce","drive":"dr","lane":"ln","highway":"hwy","court":"ct","crt":"ct","grove":"gr","parade":"pde","square":"sq","close":"cl","esplanade":"esp","boulevard":"blvd","mount":"mt","heights":"hts","track":"trk"}';
  seg text; t text; toks text[]; n int; segs text[] := '{}'; first text[]; num text := ''; street text := ''; suburb text := ''; known boolean := false; pc text := '';
begin
  foreach seg in array regexp_split_to_array(translate(lower(coalesce(p, '')), 'āēīōū', 'aeiou'), ',') loop
    t := btrim(regexp_replace(seg, '[^a-z0-9/-]+', ' ', 'g'));
    if t = '' then continue; end if;
    toks := string_to_array(t, ' ');
    loop
      n := coalesce(array_length(toks, 1), 0);
      exit when n = 0;
      if toks[n] ~ '^[0-9]{4}$' and (n > 1 or coalesce(array_length(segs, 1), 0) > 0) then pc := toks[n]; toks := toks[1:n-1];
      elsif toks[n] in ('nz', 'otago', 'aotearoa') then toks := toks[1:n-1];
      elsif n > 1 and toks[n] = 'zealand' and toks[n-1] = 'new' then toks := toks[1:n-2];
      elsif n > 1 and toks[n] = 'city' and toks[n-1] = 'dunedin' then toks := toks[1:n-2];
      elsif toks[n] = 'dunedin' and not (n > 1 and toks[n-1] in ('north', 'south', 'east', 'west', 'central')) then toks := toks[1:n-1];
      else exit;
      end if;
    end loop;
    if coalesce(array_length(toks, 1), 0) = 0 then continue; end if;
    select array_agg(coalesce(canon->>x, x) order by o) into toks from unnest(toks) with ordinality as u(x, o);
    segs := segs || array_to_string(toks, ' ');
  end loop;
  if coalesce(array_length(segs, 1), 0) = 0 then
    return jsonb_build_object('num', '', 'street', '', 'suburb', '', 'known', false, 'toks', '', 'pc', pc);
  end if;
  first := string_to_array(segs[1], ' ');
  if first[1] in ('flat', 'unit', 'apartment', 'apt') and first[2] ~ '^[0-9]+[a-z]?$' then
    if first[3] ~ '^[0-9]+[a-z]?$' then first := array[first[2] || '/' || first[3]] || first[4:];
    elsif array_length(first, 1) = 2 and array_length(segs, 1) >= 2 and split_part(segs[2], ' ', 1) ~ '^[0-9]+[a-z]?$' then
      first := array[first[2] || '/' || split_part(segs[2], ' ', 1)] || (string_to_array(segs[2], ' '))[2:]; segs := segs[2:];
    end if;
  end if;
  if first[1] = 'lot' and first[2] ~ '^[0-9]+[a-z]?$' then num := 'lot' || first[2]; first := first[3:];
  elsif first[1] ~ '^[0-9]+[a-z]?([/-][0-9]+[a-z]?)?$' then
    num := first[1]; first := first[2:];
    if num ~ '^[0-9]+$' and first[1] ~ '^[a-z]$' and coalesce(array_length(first, 1), 0) >= 3 then num := num || first[1]; first := first[2:]; end if;
  end if;
  if num <> '' and coalesce(array_length(first, 1), 0) = 0 and array_length(segs, 1) >= 2 then first := string_to_array(segs[2], ' '); segs := segs[2:]; end if;
  street := coalesce(array_to_string(first, ' '), '');
  if array_length(segs, 1) >= 2 and street <> '' then known := true; suburb := segs[2]; end if;
  return jsonb_build_object('num', num, 'street', street, 'suburb', suburb, 'known', known, 'toks', btrim(street || ' ' || suburb), 'pc', pc);
end $function$
;
CREATE OR REPLACE FUNCTION public.appraisal_addr_match(a text, b text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare x jsonb := public.appraisal_addr_parts(a); y jsonb := public.appraisal_addr_parts(b); k jsonb; s jsonb; st text; lt text; w text[];
  types constant text[] := array['st', 'rd', 'ave', 'cres', 'pl', 'tce', 'dr', 'ln', 'hwy', 'ct', 'gr', 'pde', 'sq', 'cl', 'esp', 'blvd', 'way', 'rise', 'hts', 'trk', 'mews', 'row', 'view', 'walk', 'quay', 'loop', 'glade', 'glen'];
  dirs constant text[] := array['north', 'south', 'east', 'west', 'upper', 'lower', 'extension', 'ext', 'n', 's', 'e', 'w'];
begin
  if x->>'num' = '' or x->>'num' is distinct from y->>'num' or x->>'street' = '' or y->>'street' = '' then return ''; end if;
  if x->>'pc' <> '' and y->>'pc' <> '' and x->>'pc' <> y->>'pc' then return ''; end if;
  if (x->>'known')::boolean and (y->>'known')::boolean then
    return case when x->>'street' = y->>'street' and x->>'suburb' = y->>'suburb' then 'same' else '' end;
  end if;
  if (x->>'known')::boolean or (y->>'known')::boolean then
    if (x->>'known')::boolean then k := x; s := y; else k := y; s := x; end if;
    return case when s->>'toks' = k->>'toks' then 'same' when s->>'toks' = k->>'street' then 'maybe' else '' end;
  end if;
  if x->>'toks' = y->>'toks' then return 'same'; end if;
  if length(x->>'toks') <= length(y->>'toks') then st := x->>'toks'; lt := y->>'toks'; else st := y->>'toks'; lt := x->>'toks'; end if;
  if left(lt, length(st) + 1) <> st || ' ' then return ''; end if;
  w := string_to_array(st, ' ');
  return case when w[array_length(w, 1)] = any (types) and split_part(substr(lt, length(st) + 2), ' ', 1) <> all (dirs) then 'maybe' else '' end;
end $function$
;
CREATE OR REPLACE FUNCTION public.appraisal_addr_same(a text, b text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select public.appraisal_addr_match(a, b) = 'same' $function$
;
CREATE OR REPLACE FUNCTION public.sales_addr_fold(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(lower(coalesce(t, '')),
    '^\s*(flat|unit|apartment|apt)\.?\s*(?=([0-9]+[a-z]?|[a-z])\s*/)', ''),
    '^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+', '\2/'),
    '(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)', '', 'g'),
    '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2')
$function$
;
CREATE OR REPLACE FUNCTION public.sales_key_of(p_num text, p_street text, p_suburb text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare st text := btrim(coalesce(p_street, '')); sb text := btrim(coalesce(p_suburb, ''));
begin
  if sb <> '' and right(st, length(sb) + 1) = ' ' || sb then st := btrim(left(st, length(st) - length(sb) - 1)); end if;
  if st = '' or sb = '' then return null; end if;
  return btrim(coalesce(p_num, '') || ' ' || st) || '|' || sb;
end $function$
;
CREATE OR REPLACE FUNCTION public.sales_prop_key(p_address text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if not coalesce((p->>'known')::boolean, false) then return null; end if;
  return public.sales_key_of(p->>'num', p->>'street', p->>'suburb');
end $function$
;

create table public.appraisal_views (
  id uuid not null default gen_random_uuid() primary key,
  property_id uuid references public.properties(id) on delete set null,
  title text not null default '', address text not null default '', prepared_for text not null default '', prepared_on date,
  status text not null default 'draft' check (status = any (array['draft', 'presented', 'archived', 'ready', 'sent'])),
  sections jsonb not null default '[]'::jsonb check (jsonb_typeof(sections) = 'array'),
  fields jsonb not null default '{}'::jsonb check (jsonb_typeof(fields) = 'object'),
  created_by text not null default coalesce((auth.jwt() ->> 'email'), ''),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  setup jsonb not null default '{}'::jsonb check (jsonb_typeof(setup) = 'object'),
  kind text not null default 'standard' check (kind = any (array['standard', 'bespoke'])),
  private_notes text not null default ''
);
alter table public.appraisal_views enable row level security;
create policy av_agent on public.appraisal_views for all to authenticated using (public.is_agent()) with check (public.is_agent());

create table public.property_notes (
  id uuid not null default gen_random_uuid() primary key,
  prop_key text not null check (length(prop_key) >= 1 and length(prop_key) <= 400),
  body text not null check (length(btrim(body)) >= 1 and length(btrim(body)) <= 4000),
  audience text not null default 'private' check (audience = any (array['private', 'prospects'])),
  created_by text not null check (length(created_by) <= 254),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  removed_at timestamptz, removed_by text check (length(removed_by) <= 254)
);
alter table public.property_notes enable row level security;
create policy property_notes_agent_read on public.property_notes for select to authenticated using (public.is_agent());
create policy property_notes_private_tim_only on public.property_notes as restrictive for select using (audience = 'prospects' or public.is_agent());
revoke insert, update, delete, truncate on public.property_notes from anon, authenticated;

-- the stand-in must match live where 059 leans on it: these fingerprints were read from live on 6 December 2026
do $chk$
declare want jsonb := '{"council_norm":"39802992608d1b29cd025c26c6762684","council_addr_key":"f8baf6144f6c271c544a0ae240802405","council_addr_towns":"3febcd9f764507e6615b426edcb1167c","council_addr_fits":"a5870d62493c5eab4bff7654f2f146d7","council_lookup_fits":"9d65b57d1ac0266ad4898b09bef91b1a","appraisal_addr_parts":"5f0fe71627754d74c8a6103570fe428d","appraisal_addr_match":"7ca2077097ad5dee133fa6a275b19759","appraisal_addr_same":"e9a6cc2f2e2057f520b39d9da4ffcadd","sales_addr_fold":"3b80d2597a137351f0db6c025c7a3f01","sales_key_of":"fa1b91997254f21ee3a1e59f58ca5581","sales_prop_key":"e499fd7f23ac1c3a62ef4dfcf8caa06d","is_agent":"861ed6ee5d819f8e3b21387775ef053e","jblank":"dee0cf7ebbe5899270139a51e835c283","touch_updated":"05a815bdf8eb39f6d190da40c9565c86","shared_note":"c876b2ad187a6dc116779f05457bff5b","crm_norm_value":"59c3c5eb514fcd982571b0d08fa0e611","crm_methods_before":"7d5901e2fc3c784bc089425180c02023","person_name_fits":"28b2c84f8e4e28e585369221982bb619","qa_from_profile":"90938e68bdfccb95e41dccb81f82cf3a","qa_put":"355f6fcbab834254962f4c154b365c21","profile_sync_file":"9d210e761f942fbeccebd47eabb3de32","profile_write_back":"bb1f78e93352cdda9e9c131ab21d346b","profile_file_value":"469112adeb21ed16a727cd2a9ce68804","profile_sync_draft":"18682bfd3c688ed7645414adae114d2a","agent_fv_start":"11421372d2fc7b4c0fa7d9549aaf6248","agent_fv_person":"9c0e2479397fad2f4a782ce678c0ca54","agent_inspection_start":"96c72e3624ca69a26565d36214005981","merge_property_person":"1d249954fbe2206235f2dde3e458e636"}';
  want_stripped jsonb := '{"person_find":"43da41ed3903b5148bf943907972af93","person_link":"e9f527bb0dabfe6229732524f64d2a1f","profile_record":"7b293771bae0735fb557dbb3d0e385b2","qa_mine":"244d3899f090e9ecd331198c9cafc412","agent_person_link_resolve":"d7ec5e833f7b434551fb440da5b927b0"}';
  k text; bad text := '';
begin
  for k in select jsonb_object_keys(want) loop
    if (select md5(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = k) is distinct from want->>k then bad := bad || k || ' '; end if;
  end loop;
  for k in select jsonb_object_keys(want_stripped) loop
    if (select md5(regexp_replace(pg_get_functiondef(p.oid), E'\\n[ ]*--[^\\n]*', '', 'g')) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = k) is distinct from want_stripped->>k then bad := bad || k || ' '; end if;
  end loop;
  if bad <> '' then raise exception 'The stand-in differs from live: %', bad; end if;
end $chk$;
