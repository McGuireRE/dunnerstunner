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

-- are these the same home, for a tenure read from the land records? By the address key, else word for word
create function public.tenure_same_home(p_addr1 text, p_sub1 text, p_addr2 text, p_sub2 text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(public.sales_addr_key(p_addr1, p_sub1), lower(btrim(coalesce(p_addr1, '') || ', ' || coalesce(p_sub1, ''))))
       = coalesce(public.sales_addr_key(p_addr2, p_sub2), lower(btrim(coalesce(p_addr2, '') || ', ' || coalesce(p_sub2, '')))) $$;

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

-- a comparable: after its library (a_) and for-sale (b_) links are settled, before the guard
create function public.appraisal_comp_tenure() returns trigger language plpgsql security definer set search_path = public as $$
declare joined_sale boolean; joined_home boolean; t record;
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  if tg_op = 'UPDATE' and new.tenure_source = 'linz' and new.tenure is not distinct from old.tenure and (new.address, new.suburb) is distinct from (old.address, old.suburb)
     and not public.tenure_same_home(new.address, new.suburb, old.address, old.suburb) then
    new.tenure := null; new.tenure_source := null;
  end if;
  joined_sale := new.sale_id is not null and (tg_op = 'INSERT' or new.sale_id is distinct from old.sale_id);
  joined_home := new.for_sale_id is not null and (tg_op = 'INSERT' or new.for_sale_id is distinct from old.for_sale_id);
  if joined_sale then
    select s.tenure, s.tenure_source, s.address, s.suburb into t from public.market_sales s where s.id = new.sale_id;
    if t.tenure is not null and new.tenure is null and (t.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      new.tenure := t.tenure; new.tenure_source := t.tenure_source;
    elsif t.tenure is null and new.tenure is not null and (new.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      update public.market_sales set tenure = new.tenure, tenure_source = new.tenure_source where id = new.sale_id and tenure is null;
    end if;
  end if;
  if joined_home then
    select h.tenure, h.tenure_source, h.address, h.suburb into t from public.for_sale_homes h where h.id = new.for_sale_id;
    if t.tenure is not null and new.tenure is null and (t.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      new.tenure := t.tenure; new.tenure_source := t.tenure_source;
    elsif t.tenure is null and new.tenure is not null and (new.tenure_source = 'tim' or public.tenure_same_home(new.address, new.suburb, t.address, t.suburb)) then
      update public.for_sale_homes set tenure = new.tenure, tenure_source = new.tenure_source where id = new.for_sale_id and tenure is null;
    end if;
  end if;
  return new;
end $$;
create trigger appraisal_comps_c_tenure before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_tenure();

-- Tim taps a tenure ('tim'), or the page files what the land records said for the address it asked about ('linz'). Kept on the comparable and on
-- the sale or home for sale it is linked to. His tap also puts right the same home on his other appraisals not sent yet, unless he tapped one there.
-- Answers what the comparable holds now: { id, tenure, tenure_source, kept }, kept false when nothing was changed.
create function public.agent_comp_tenure(p_comp uuid, p_tenure text, p_source text default 'tim', p_address text default null, p_suburb text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.appraisal_comps; kept boolean := false;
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
    update public.market_sales s set tenure = p_tenure, tenure_source = p_source where s.id = c.sale_id and (s.tenure, s.tenure_source) is distinct from (p_tenure, p_source)
       and (p_source = 'tim' or (s.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, s.address, s.suburb)));
    update public.for_sale_homes h set tenure = p_tenure, tenure_source = p_source where h.id = c.for_sale_id and (h.tenure, h.tenure_source) is distinct from (p_tenure, p_source)
       and (p_source = 'tim' or (h.tenure_source is distinct from 'tim' and public.tenure_same_home(c.address, c.suburb, h.address, h.suburb)));
    if p_source = 'tim' then
      update public.appraisal_comps o set tenure = p_tenure, tenure_source = 'tim' where o.id <> c.id and (o.sale_id = c.sale_id or o.for_sale_id = c.for_sale_id) and o.tenure_source is distinct from 'tim'
         and not exists (select 1 from public.appraisal_views v where v.id = o.appraisal_id and v.status = 'sent');
    end if;
  end if;
  return (select jsonb_build_object('id', x.id, 'tenure', x.tenure, 'tenure_source', x.tenure_source, 'kept', kept) from public.appraisal_comps x where x.id = c.id);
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

revoke all on function public.tenure_same_home(text, text, text, text), public.tenure_address_moved(), public.appraisal_comp_tenure() from public, anon, authenticated;
revoke all on function public.agent_comp_tenure(uuid, text, text, text, text) from public, anon;
grant execute on function public.agent_comp_tenure(uuid, text, text, text, text) to authenticated;
