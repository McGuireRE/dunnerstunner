-- 055: a house number's letter is the same with or without a space, on any street (found on live, 3 December 2026: "19 B Esplanade"
-- and "19B Esplanade", "344 C Highgate" and "344C Highgate" keyed apart, because 034's appraisal_addr_parts joins "19 B" only when two
-- or more words follow it, so a one-word street such as Highgate or Esplanade kept them apart).
-- Builds on 054 (applied). Additive: one function replaced with the same signature and grants (create or replace keeps them), and the
-- stored keys brought into line with it. 034's appraisal_addr_parts, which the appraisal's own address checks use, is not changed.
-- No signed record, signature, fingerprint, trigger or sealed copy changes; no row is deleted or merged.
--
--   sales_addr_fold   054's fold, then a single letter after a house number joined to it when another word follows: "19 b esplanade"
--                     as "19b esplanade", "2/14 b highgate" as "2/14b highgate". Lot numbers ("lot 2 ..."), unit slashes and "14a" against
--                     "14" stay as they were: the letter is joined only straight after the number at the start, with a space between.
--   the stored keys   market_sales.addr_key is a stored generated column, so the sales whose key changes are touched (their address set to
--                     itself) to recompute it; their updated_at moves to now (they did change). Every other sale is left alone.
--   moved with them   property notes and corrections keyed to an old key move to the new one (as 054 does when an import fills an
--                     address). Where two keys become one and both hold Tim's active correction of the same field from the same date,
--                     the newer stays and the older is marked cleared (kept, by '055 joined two spellings'). sale_removals keys are
--                     worked out again too, so a removed sale stays removed under either spelling.
--   not merged        two sales that now share a key and a date stay two rows: tests/address-letter-check.sql lists them (read only)
--                     for Tim to look at.

create or replace function public.sales_addr_fold(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(lower(coalesce(t, '')),
    '^\s*(flat|unit|apartment|apt)\.?\s*(?=([0-9]+[a-z]?|[a-z])\s*/)', ''),
    '^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+', '\2/'),
    '(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)', '', 'g'),
    '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2')
$$;

do $rekey$
declare m record; who constant text := '055 joined two spellings';
begin
  -- each old key and the key it becomes, from the sales whose key changes
  create temporary table rekey_055 as
    select distinct ms.addr_key as o, public.sales_addr_key(ms.address, ms.suburb) as n
      from public.market_sales ms
     where ms.addr_key is not null and ms.addr_key is distinct from public.sales_addr_key(ms.address, ms.suburb);
  for m in select o, n from rekey_055 where n is not null order by o, n loop
    -- a clash on the same field and date: the newer correction stays, the older is cleared (kept)
    update public.sale_corrections a set cleared_at = now(), cleared_by = who
     where a.cleared_at is null and a.prop_key in (m.o, m.n)
       and exists (select 1 from public.sale_corrections b where b.cleared_at is null and b.id <> a.id and b.prop_key in (m.o, m.n) and b.prop_key <> a.prop_key
                     and b.field = a.field and b.sold_on = a.sold_on and b.sale_id is not distinct from a.sale_id
                     and (b.set_at, b.id::text) > (a.set_at, a.id::text));
    update public.sale_corrections set prop_key = m.n where prop_key = m.o;
    update public.property_notes set prop_key = m.n where prop_key = m.o;
  end loop;
  update public.sale_removals x set addr_key = public.sales_addr_key(x.address, x.suburb)
   where x.addr_key is distinct from public.sales_addr_key(x.address, x.suburb) and public.sales_addr_key(x.address, x.suburb) is not null;
  -- the stored key, worked out again for the sales whose key changes
  update public.market_sales ms set address = ms.address where ms.addr_key is distinct from public.sales_addr_key(ms.address, ms.suburb);
  drop table rekey_055;
end $rekey$;
