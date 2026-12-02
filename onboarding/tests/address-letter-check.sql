-- Read only: what migration 055 (a house number's letter with or without a space) would change, run BEFORE 055 is applied. It writes
-- nothing (one SELECT). It works out each new key the way 055's sales_addr_fold does (054's fold, then the letter joined to the number)
-- and lists:
--   key changes        each sale whose stored key would change
--   would share        two sales that would then share a key AND a sale date (possible duplicates: 055 keeps both, for Tim to look at)
--   note moves         property notes keyed to a key that changes (055 moves them)
--   correction moves   Tim's corrections keyed to a key that changes (055 moves them; a clash on the same field and date keeps the newer)
--   removal rekeys     removed sales whose key changes (055 works it out again, so they stay removed)
--   property file keys property files whose key would change (worked out when read, so nothing to move; listed so links can be checked)
with nk as (
  select ms.id, ms.address, ms.suburb, ms.sold_on, ms.price, ms.listing_id, ms.addr_key as old_key,
         public.sales_addr_key(regexp_replace(public.sales_addr_fold(ms.address), '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2'), ms.suburb) as new_key
    from public.market_sales ms),
moved as (select distinct old_key, new_key from nk where old_key is distinct from new_key and old_key is not null and new_key is not null)
select 'key changes' as what, nk.id::text as id, nk.address, nk.suburb, nk.sold_on, nk.price, nk.old_key, nk.new_key, null::text as other
  from nk where nk.old_key is distinct from nk.new_key
union all
select 'would share', a.id::text, a.address, a.suburb, a.sold_on, a.price, a.old_key, a.new_key, b.id::text || ' ' || b.address || ' $' || b.price
  from nk a join nk b on a.new_key = b.new_key and a.sold_on = b.sold_on and a.id < b.id
 where (a.old_key is distinct from a.new_key or b.old_key is distinct from b.new_key)
union all
select 'note moves', n.id::text, left(n.body, 60), n.audience, null, null, n.prop_key, m.new_key, null from public.property_notes n join moved m on m.old_key = n.prop_key
union all
select 'correction moves', c.id::text, c.field, case when c.cleared_at is null then 'active' else 'cleared' end, c.sold_on, null, c.prop_key, m.new_key,
       (select string_agg(x.id::text, ' ') from public.sale_corrections x where x.prop_key = m.new_key and x.cleared_at is null and c.cleared_at is null
          and x.field = c.field and x.sold_on = c.sold_on and x.sale_id is not distinct from c.sale_id)
  from public.sale_corrections c join moved m on m.old_key = c.prop_key
union all
select 'removal rekeys', x.id::text, x.address, x.suburb, x.sold_on, x.price, x.addr_key,
       public.sales_addr_key(regexp_replace(public.sales_addr_fold(x.address), '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2'), x.suburb), null
  from public.sale_removals x
 where x.addr_key is distinct from public.sales_addr_key(regexp_replace(public.sales_addr_fold(x.address), '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2'), x.suburb)
union all
select 'property file keys', p.id::text, p.address, null, null, null, public.sales_prop_key(p.address),
       public.sales_prop_key(regexp_replace(public.sales_addr_fold(p.address), '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2')), null
  from public.properties p
 where public.sales_prop_key(p.address) is distinct from public.sales_prop_key(regexp_replace(public.sales_addr_fold(p.address), '^(\s*(?:[0-9]+[a-z]?\s*/\s*)?[0-9]+)\s+([a-z])(?=\s+[a-z])', '\1\2'))
order by 1, 7, 2;
