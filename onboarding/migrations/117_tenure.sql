-- 117 (taken after 116): tenure (freehold, cross-lease, unit title, leasehold) in the appraisal's comparison. Tim, 7:45pm NZDT 28 December 2026:
-- "important property features for comparing in appraisals: property tenure"; 8:07pm, his answers on the storyboard; 8:10pm, by card: "Yes to both, build it".
-- NOT applied. Tests: tests/tenure-rollback.js. Undo: 117_tenure_undo.sql.
--
-- Kept with the home it belongs to, so it is found once: tenure and tenure_source on market_sales (a sale), for_sale_homes (a home for sale) and
--   appraisal_comps (a comparable). tenure_source is 'linz' (read from the LINZ land records) or 'tim' (he tapped it). What Tim tapped is never
--   replaced by the land records. No new table, and no stored row is changed by this file.
-- A comparable takes the tenure of the sale or home it is linked to when it joins it, and gives its own to one that has none.
-- A tenure read from the land records belongs to the address it was read for: when a home's address changes it is let go, and is looked up again.
--   One Tim tapped stays.
-- The sellers' own tenure is already on the property profile (title_type) and is not copied here.
-- New: agent_comp_tenure (Tim's tap, or what the lookup found), and two trigger functions. A sent appraisal's comparables stay locked by 034's guard.
-- Replaced from their live text, checked first: ap_subject (lets the sellers' tenure through, one of the five words only), agent_appraisal_new_version
--   (copies the two columns), appraisal_snapshot_build (seals a comparable's tenure, never where it came from; look 15). Copies already sent keep their look.

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.ap_subject(jsonb,boolean)'::regprocedure)) <> '664d72b8e182adadee924c6c153965be'
     or md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure)) <> 'cd2c6a15d4a94b31bb48432f32608a51'
     or md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> 'be3cdf2c19df91fb557f1c9023f36f8b' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

alter table public.market_sales add column tenure text, add column tenure_source text,
  add constraint market_sales_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
alter table public.for_sale_homes add column tenure text, add column tenure_source text,
  add constraint for_sale_homes_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
alter table public.appraisal_comps add column tenure text, add column tenure_source text,
  add constraint appraisal_comps_tenure_ok check ((tenure is null) = (tenure_source is null) and (tenure is null or tenure in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share')) and (tenure_source is null or tenure_source in ('linz', 'tim')));
comment on column public.market_sales.tenure is '117: how the land is owned. From the LINZ land records or Tim (tenure_source)';
comment on column public.for_sale_homes.tenure is '117: how the land is owned. From the LINZ land records or Tim (tenure_source)';
comment on column public.appraisal_comps.tenure is '117: how the land is owned, shown beside the sellers'' own. From the LINZ land records or Tim (tenure_source, his alone: never sealed)';

-- the address key, only where it can be trusted to be one home: a number (with its flat or lot) then a street, and no flat, level, number or letter
-- after the street, which the key leaves out ("Apartment 5, Level 2, 14 ...", "14 ... Street, Flat 2"). Null otherwise. The words are fn/property_lookup_core.ts's
create function public.tenure_key(p_address text, p_suburb text) returns text language sql immutable set search_path = public as $$
  select case when (k ~ '^(lot ?[0-9]+[a-z]? )?(([0-9]+[a-z]?|[a-z])/)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? [a-z]' or k ~ '^lot ?[0-9]+[a-z]? [a-z]')
      and tail !~ '\m(flat|unit|apartment|apt|penthouse|villa|townhouse|house|suite|studio|lot|level|floor|storey|story|ground|basement|loft|attic|annexe?|maisonette|dwelling|flat[a-z]|unit[a-z]|apartments|building|tower|wing|duplex|cottage|sleepout|boatshed|garage|gf|ph|block|rear|front|upstairs|downstairs)\M'
      and tail !~ '[0-9]' and tail !~ '\m(upper|lower|top|bottom|back|left|right|middle|side) *($|[-,)/])' and tail !~ '(^|[-,( /&])[a-z]($|[-,) /&])'
      -- and past a comma or bracket, nothing but its own suburb and the city: whatever else is there ("Left", "GF") could be a part of it
      and regexp_replace(replace(regexp_replace(coalesce(substring(tail from '[,(].*$'), ''), '\msaint\M', 'st', 'g'), regexp_replace(replace(lower(btrim(coalesce(p_suburb, ''))), '.', ''), '\msaint\M', 'st', 'g'), ''), '\m(dunedin|otago|city)\M|[^a-z0-9]', '', 'g') = '' then k end
    from (select public.sales_addr_key(p_address, p_suburb) k,
      -- after the street's own word, looked for only before the first comma or bracket (a highway's number is its name), or after the house number where it
      -- has none ("Highgate", whatever the suburb is called); a postcode, ", RD 2" and "New Zealand" don't count
      case when a ~ '^((flat|unit|apartment|apt|lot) *)?([0-9a-z]+ *[,/]? *)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? [^,(0-9]*\m(street|st|road|rd|avenue|ave|terrace|tce|place|pl|crescent|cres|drive|dr|lane|ln|way|court|ct|close|cl|grove|gr|parade|pde|esplanade|quay|rise|view|heights|square|sq|track|mews|row|walk|hill|loop|line|boulevard|blvd|highway|hwy|sh)\M' then regexp_replace(regexp_replace(a, '^.*?\m(street|st|road|rd|avenue|ave|terrace|tce|place|pl|crescent|cres|drive|dr|lane|ln|way|court|ct|close|cl|grove|gr|parade|pde|esplanade|quay|rise|view|heights|square|sq|track|mews|row|walk|hill|loop|line|boulevard|blvd|highway|hwy|sh)\M', ''), case when a ~ '^[^,(]*\m(highway|hwy|sh)\M' then '^ *[0-9]+[a-z]?\M' else '^$' end, '')
        else regexp_replace(a, '^((flat|unit|apartment|apt|lot) *)?([0-9a-z]+ *[,/]? *)?[0-9]+[a-z]?(-[0-9]+[a-z]?)? ', '') end tail
      from (select regexp_replace(regexp_replace(regexp_replace(lower(btrim(regexp_replace(regexp_replace(regexp_replace(translate(coalesce(p_address, ''), chr(160), ' '), '([A-Za-z]{2})\.(?=[A-Za-z])', '\1 ', 'g'), '\.(?![0-9])', '', 'g'), '\s+', ' ', 'g'))), '[, ]+(new zealand|nz)$', ''), '[, ]+9[0-9]{3}$', ''), ', *rd[. ]?[0-9]+\M', '', 'g') a) z) q $$;
-- are these the same home? By that key, else word for word
create function public.tenure_same_home(p_addr1 text, p_sub1 text, p_addr2 text, p_sub2 text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(k1 = k2, w1 = w2 and w1 <> ',')
    from (select public.tenure_key(p_addr1, p_sub1) k1, public.tenure_key(p_addr2, p_sub2) k2,
      lower(regexp_replace(btrim(coalesce(p_addr1, '')) || ',' || btrim(coalesce(p_sub1, '')), '\s+', ' ', 'g')) w1, lower(regexp_replace(btrim(coalesce(p_addr2, '')) || ',' || btrim(coalesce(p_sub2, '')), '\s+', ' ', 'g')) w2) q $$;

-- a sale or a home for sale whose address changed: a tenure read for the old address is let go
create function public.tenure_address_moved() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
     and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
    new.tenure := null; new.tenure_source := null;
  end if;
  return new;
end $$;
create trigger market_sales_tenure before update of address, suburb on public.market_sales for each row execute function public.tenure_address_moved();
create trigger for_sale_homes_s_tenure before update of address, suburb on public.for_sale_homes for each row execute function public.tenure_address_moved();

-- what is already known of a home: from the sale or home for sale it is linked to (or that one was sold as), else any with the same address. Tim's
-- word first, then the linked one's
create function public.tenure_known(p_address text, p_suburb text, p_sale uuid, p_home uuid) returns table (tenure text, source text)
language sql stable security definer set search_path = public as $$
  with k as (select public.sales_addr_key(p_address, p_suburb) as key, (select h.sale_id from public.for_sale_homes h where h.id = p_home) as sold)
  select q.t, q.src from (
    select s.tenure t, s.tenure_source src, coalesce(s.id = p_sale or s.id = k.sold, false) linked, s.address, s.suburb, s.updated_at from k, public.market_sales s
      where s.id = p_sale or s.id = k.sold or s.addr_key = k.key
    union all
    select h.tenure, h.tenure_source, coalesce(h.id = p_home or h.sale_id = p_sale, false), h.address, h.suburb, h.updated_at from k, public.for_sale_homes h
      where h.id = p_home or h.sale_id = p_sale or h.addr_key = k.key) q
  where q.t is not null and ((q.linked and q.src = 'tim') or public.tenure_same_home(p_address, p_suburb, q.address, q.suburb))
  order by (q.src = 'tim') desc, q.linked desc, q.updated_at desc limit 1 $$;

-- kept with the home: on the sale and home for sale it is linked to, and any other with the same address. Tim's word replaces the land records', never
-- the other way round. p_new: just tapped or just read, so it replaces an earlier one of the same kind; otherwise it only fills in or outranks
create function public.tenure_give(p_address text, p_suburb text, p_sale uuid, p_home uuid, p_tenure text, p_source text, p_new boolean) returns void
language plpgsql security definer set search_path = public as $$
declare k text := public.sales_addr_key(p_address, p_suburb); sold uuid := (select h.sale_id from public.for_sale_homes h where h.id = p_home);
begin
  update public.market_sales s set tenure = p_tenure, tenure_source = p_source
    where (s.id = p_sale or s.id = sold or s.addr_key = k) and (s.tenure, s.tenure_source) is distinct from (p_tenure, p_source)
      and (((s.id = p_sale or s.id = sold) and p_source = 'tim') or public.tenure_same_home(p_address, p_suburb, s.address, s.suburb))
      and (s.tenure is null or (s.tenure_source = 'linz' and (p_source = 'tim' or p_new)) or (p_source = 'tim' and p_new));
  update public.for_sale_homes h set tenure = p_tenure, tenure_source = p_source
    where (h.id = p_home or h.sale_id = p_sale or h.addr_key = k) and (h.tenure, h.tenure_source) is distinct from (p_tenure, p_source)
      and (((h.id = p_home or h.sale_id = p_sale) and p_source = 'tim') or public.tenure_same_home(p_address, p_suburb, h.address, h.suburb))
      and (h.tenure is null or (h.tenure_source = 'linz' and (p_source = 'tim' or p_new)) or (p_source = 'tim' and p_new));
end $$;

-- a comparable: after its library (a_) and for-sale (b_) links are settled, before the guard. A new one, or one whose address or link changed, takes what
-- is known of the home; a new one, or one whose link changed, gives what it has (an address corrected isn't his word on the new address). Ticked wording
-- that mentions how a home is owned is unticked when the tenure known for this home changes or is let go, but not by a first answer, nor words he ticks in that same save
create function public.appraisal_comp_tenure() returns trigger language plpgsql security definer set search_path = public as $$
declare was text; k record;
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if tg_op = 'UPDATE' then
    was := old.tenure;
    if new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
       and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
      new.tenure := null; new.tenure_source := null;
    end if;
  else was := new.tenure; end if;
  if tg_op = 'INSERT' or (new.sale_id, new.for_sale_id, new.address, new.suburb) is distinct from (old.sale_id, old.for_sale_id, old.address, old.suburb) then
    if new.tenure_source is distinct from 'tim' then
      select * into k from public.tenure_known(new.address, new.suburb, new.sale_id, new.for_sale_id);
      if k.tenure is not null and (new.tenure is null or k.source = 'tim') then new.tenure := k.tenure; new.tenure_source := k.source; end if;
    end if;
    if new.tenure is not null and (tg_op = 'INSERT' or (new.sale_id, new.for_sale_id) is distinct from (old.sale_id, old.for_sale_id)) then perform public.tenure_give(new.address, new.suburb, new.sale_id, new.for_sale_id, new.tenure, new.tenure_source, false); end if;
  end if;
  if new.compare_ticked and was is not null and new.tenure is distinct from was and new.compare_text ~* '(free ?hold|cross[- ]?lease|lease ?hold|unit title|company share|body corp|ground (rent|lease)|shared title|tenure)' then
    if tg_op = 'INSERT' then new.compare_ticked := false;
    elsif old.compare_ticked and new.compare_text is not distinct from old.compare_text then new.compare_ticked := false; end if;
  end if;
  return new;
end $$;
create trigger appraisal_comps_c_tenure before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_tenure();

-- Tim taps a tenure ('tim'), or the page files what the land records said for the address it asked about ('linz'). Kept on the comparable and with the
-- home (tenure_give). His tap also puts right the same home on his other appraisals not sent yet, unless he tapped a different one there.
-- Answers what the comparable holds now: { id, tenure, tenure_source, compare_ticked, kept, unticked_on }: kept false when nothing was changed, unticked_on
-- the addresses of his other appraisals where it took the tick off this home's wording.
create function public.agent_comp_tenure(p_comp uuid, p_tenure text, p_source text default 'tim', p_address text default null, p_suburb text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; kept boolean := false; others uuid[]; ticked uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_source is null or p_source not in ('tim', 'linz') then raise exception 'Unknown source'; end if;
  if p_tenure is null or p_tenure not in ('Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share') then raise exception 'Pick a tenure from the list'; end if;
  select * into c from public.appraisal_comps where id = p_comp for update;
  if not found then raise exception 'That comparable isn''t there any more'; end if;
  if exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent') then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  -- the land records never replace his tap, and an answer for an address the comparable no longer has is left out
  if p_source = 'tim' or (c.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, p_address, p_suburb)) then
    kept := true;
    update public.appraisal_comps set tenure = p_tenure, tenure_source = p_source where id = c.id;
    perform public.tenure_give(c.address, c.suburb, c.sale_id, c.for_sale_id, p_tenure, p_source, true);
    if p_source = 'tim' then
      -- (one still holding what this one held is one his earlier tap here put there, or the same answer: it is put right too)
      select array_agg(o.id), array_agg(o.id) filter (where o.compare_ticked) into others, ticked from public.appraisal_comps o
        where o.id <> c.id and (o.tenure_source is distinct from 'tim' or o.tenure is not distinct from c.tenure)
          and (o.sale_id = c.sale_id or o.for_sale_id = c.for_sale_id or public.tenure_same_home(c.address, c.suburb, o.address, o.suburb))
          and not exists (select 1 from public.appraisal_views v where v.id = o.appraisal_id and v.status = 'sent');
      update public.appraisal_comps o set tenure = p_tenure, tenure_source = 'tim' where o.id = any(others);
    end if;
  end if;
  return (select jsonb_build_object('id', x.id, 'tenure', x.tenure, 'tenure_source', x.tenure_source, 'compare_ticked', x.compare_ticked, 'kept', kept,
      'unticked_on', coalesce((select jsonb_agg(distinct v.address) from public.appraisal_comps o join public.appraisal_views v on v.id = o.appraisal_id where o.id = any(ticked) and not o.compare_ticked and o.appraisal_id <> x.appraisal_id), '[]'))
    from public.appraisal_comps x where x.id = c.id);
end $$;

-- the three replaced functions: their live text with only these lines changed
do $x$
declare d text;
begin
  d := pg_get_functiondef('public.ap_subject(jsonb,boolean)'::regprocedure);
  d := replace(d, '''parking'', ''cv'')', '''parking'', ''cv'', ''tenure'')');
  d := replace(d, 'coalesce(p_cv, false))' || E'\n', 'coalesce(p_cv, false)) and (k <> ''tenure'' or v #>> ''{}'' in (''Freehold'', ''Leasehold'', ''Cross-lease'', ''Unit title'', ''Company share''))' || E'\n');
  execute d;
  d := pg_get_functiondef('public.agent_appraisal_new_version(uuid)'::regprocedure);
  d := replace(d, 'gathered_at, photo_hints)' || E'\n', 'gathered_at, photo_hints, tenure, tenure_source)' || E'\n');
  d := replace(d, 'c.gathered_at, c.photo_hints)' || E'\n', 'c.gathered_at, c.photo_hints, c.tenure, c.tenure_source)' || E'\n');
  execute d;
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, '''cv'', c.cv, ''agency''', '''cv'', c.cv, ''tenure'', c.tenure, ''agency''');
  d := replace(d, '''look'', 14,', '''look'', 15,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.ap_subject(jsonb,boolean)'::regprocedure)) <> 'be155b2ad956034554860d55983ee6bf'
     or md5((select prosrc from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure)) <> '23acfe4cc92f53b5acd96b14ea29f7dc'
     or md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '6dfe4b5bfdd0133152177947f3b9ef85' then
    raise exception '117: a replaced function did not come out as written';
  end if;
end $x$;

revoke all on function public.tenure_key(text, text), public.tenure_same_home(text, text, text, text), public.tenure_address_moved(), public.appraisal_comp_tenure(),
  public.tenure_known(text, text, uuid, uuid), public.tenure_give(text, text, uuid, uuid, text, text, boolean) from public, anon, authenticated;
revoke all on function public.agent_comp_tenure(uuid, text, text, text, text) from public, anon;
grant execute on function public.agent_comp_tenure(uuid, text, text, text, text) to authenticated;
