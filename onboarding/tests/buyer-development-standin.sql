-- A local PostgreSQL stand-in addition for migration 085's rollback test (tests/buyer-development-rollback.js). LOCAL PostgreSQL ONLY, NEVER
-- the live project (live has all of this already). Chain: tests/timeline2-standin.sql's (to 074), then 075 as a real migration, then this
-- file, then the block.
-- 085 replaces appraisal_section_clean (050), which the people chain leaves out. This adds it and the small helpers it calls, copied word
-- for word from their migrations (037, 050 and 051); the function gives the live one's fingerprint (md5 of pg_get_functiondef
-- 45132c4c6fb40d972c95c7d597d4b7ea, read with a SELECT on 24 December 2026).
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
create or replace function public.ap_s(v jsonb) returns jsonb language sql immutable set search_path = public as $$ select case when jsonb_typeof(v) = 'string' then v end $$;
create or replace function public.ap_n(v jsonb) returns jsonb language sql immutable set search_path = public as $$ select case when jsonb_typeof(v) = 'number' then v end $$;
create or replace function public.ap_b(v jsonb) returns jsonb language sql immutable set search_path = public as $$ select case when jsonb_typeof(v) = 'boolean' then v end $$;
create or replace function public.ap_lines(v jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg(case when jsonb_typeof(x) = 'string' then x else x->'text' end order by i), '[]'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end) with ordinality as e(x, i)
   where jsonb_typeof(x) = 'string' or (jsonb_typeof(x) = 'object' and x->'ticked' = 'true'::jsonb and jsonb_typeof(x->'text') = 'string')
$$;
create or replace function public.ap_lines_opt(v jsonb) returns jsonb language sql immutable set search_path = public as $$
  select case when jsonb_typeof(v) = 'array' then public.ap_lines(v) end
$$;
create or replace function public.ap_rows(v jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg((select coalesce(jsonb_agg(case when jsonb_typeof(c) = 'string' then c when jsonb_typeof(c) = 'number' then to_jsonb(c #>> '{}') else '""'::jsonb end order by j), '[]'::jsonb)
                               from jsonb_array_elements(r) with ordinality as f(c, j)) order by i), '[]'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end) with ordinality as e(r, i) where jsonb_typeof(r) = 'array'
$$;
create or replace function public.ap_docs_items(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare it jsonb; o jsonb := '[]'::jsonb; ids text[] := '{}'; id text; k text; ttl text; one jsonb; n int := 0;
  dflt constant jsonb := '{"rea_agency":"REA Agency Agreement Guide","rea_sale":"REA Sale and Purchase Agreement Guide","sample_agreement":"Sample agency agreement","packages":"Marketing packages"}'::jsonb;
begin
  if jsonb_typeof(p) is distinct from 'array' then
    p := '[{"kind":"std","std":"rea_agency"},{"kind":"std","std":"rea_sale"},{"kind":"std","std":"sample_agreement"},{"kind":"std","std":"packages"}]'::jsonb;
  end if;
  for it in select x from jsonb_array_elements(p) x loop
    exit when n >= 20;
    continue when jsonb_typeof(it) is distinct from 'object';
    k := it->>'kind';
    ttl := case when jsonb_typeof(it->'title') = 'string' then btrim(regexp_replace(it->>'title', '\s+', ' ', 'g')) else '' end;
    continue when length(ttl) > 120;
    if k = 'std' and jsonb_typeof(it->'std') = 'string' and dflt ? (it->>'std') then
      id := it->>'std'; if ttl = '' then ttl := dflt->>id; end if;
      one := jsonb_build_object('id', id, 'kind', 'std', 'std', id, 'title', ttl);
    elsif k = 'file' and coalesce(it->>'doc', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and ttl <> '' then
      id := 'd-' || (it->>'doc');
      one := jsonb_build_object('id', id, 'kind', 'file', 'doc', it->>'doc', 'title', ttl);
    -- 051: a document from Tim's standard documents library, by its id (sealed as a copy of one version at Send)
    elsif k = 'lib' and coalesce(it->>'lib', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and ttl <> '' then
      id := 'g-' || (it->>'lib');
      one := jsonb_build_object('id', id, 'kind', 'lib', 'lib', it->>'lib', 'title', ttl);
    elsif k = 'link' and jsonb_typeof(it->'url') = 'string' and (it->>'url') ~ '^https://[^[:space:]"''<>]+$' and length(it->>'url') <= 1000
          and coalesce(it->>'id', '') ~ '^l-[a-z0-9]{4,20}$' and ttl <> '' then
      id := it->>'id';
      one := jsonb_build_object('id', id, 'kind', 'link', 'url', it->>'url', 'title', ttl);
    else continue; end if;
    continue when id = any(ids);
    ids := ids || id; o := o || jsonb_build_array(one); n := n + 1;
  end loop;
  -- the Real Estate Authority guides: always given, so always there (they can be moved, never removed)
  if not ('rea_sale' = any(ids)) then o := jsonb_build_array(jsonb_build_object('id', 'rea_sale', 'kind', 'std', 'std', 'rea_sale', 'title', dflt->>'rea_sale')) || o; end if;
  if not ('rea_agency' = any(ids)) then o := jsonb_build_array(jsonb_build_object('id', 'rea_agency', 'kind', 'std', 'std', 'rea_agency', 'title', dflt->>'rea_agency')) || o; end if;
  return o;
end $$;
create or replace function public.appraisal_section_clean(s jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare t text; o jsonb; x jsonb;
begin
  if jsonb_typeof(s) is distinct from 'object' then return null; end if;
  t := s->>'type';
  o := case
    when t in ('heading', 'note', 'byline') then jsonb_build_object('text', public.ap_s(s->'text'))
    when t = 'para' then jsonb_build_object('text', public.ap_s(s->'text'), 'cls', public.ap_s(s->'cls'))
    when t = 'list' then jsonb_build_object('items', public.ap_lines(s->'items'), 'ordered', public.ap_b(s->'ordered'))
    when t in ('table', 'methods') then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'rows', public.ap_rows(s->'rows'))
    when t = 'ranges' then jsonb_build_object('head', public.ap_lines_opt(s->'head'))
    when t = 'method' then '{}'::jsonb
    when t = 'opinion' then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'table', public.ap_b(s->'table'), 'wording', public.ap_s(s->'wording'))
    -- the personal video (038's look): YouTube or Vimeo only, the id (and Vimeo's hash) in the forms the page builds links from
    when t = 'pvideo' then case
        when s->>'provider' = 'youtube' and coalesce(s->>'id', '') ~ '^[A-Za-z0-9_-]{11}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'youtube', 'id', s->>'id')
        when s->>'provider' = 'vimeo' and coalesce(s->>'id', '') ~ '^[0-9]{6,12}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'vimeo', 'id', s->>'id',
          'hash', case when coalesce(s->>'hash', '') ~ '^[0-9a-f]{6,20}$' then s->>'hash' end) end
    when t in ('wave', 'campaign') then jsonb_build_object('title', public.ap_s(s->'title'), 'subtitle', public.ap_s(s->'subtitle'), 'marker', public.ap_n(s->'marker'),
        'markerLabel', public.ap_s(s->'markerLabel'), 'trickle', public.ap_s(s->'trickle'), 'tail', public.ap_s(s->'tail'), 'caption', public.ap_s(s->'caption'),
        'bars', (select coalesce(jsonb_agg(jsonb_build_object('label', public.ap_s(b->'label'), 'pct', public.ap_n(b->'pct')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'bars') = 'array' then s->'bars' else '[]'::jsonb end) with ordinality as e(b, i) where jsonb_typeof(b) = 'object'))
    when t = 'methodcards' then jsonb_build_object('rec', public.ap_s(s->'rec'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(m->'key'), 'name', public.ap_s(m->'name'), 'how', public.ap_s(m->'how'), 'suits', public.ap_s(m->'suits'), 'know', public.ap_s(m->'know')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(m, i) where jsonb_typeof(m) = 'object'))
    when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(p->'key'), 'name', public.ap_s(p->'name'), 'price', public.ap_n(p->'price'), 'tagline', public.ap_s(p->'tagline'),
                    'items', public.ap_lines(p->'items'), 'rec', public.ap_b(p->'rec')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(p, i) where jsonb_typeof(p) = 'object'))
    when t = 'panel' then jsonb_build_object('title', public.ap_s(s->'title'), 'items', public.ap_lines(s->'items'))
    when t = 'header' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'src', public.ap_s(s->'src'), 'asset', public.ap_s(s->'asset'), 'clip', public.ap_s(s->'clip'),
        'url', case when s->>'url' ~ '^https://[^[:space:]"''<>]+$' then s->'url' end, 'kind', public.ap_s(s->'kind'), 'credit', public.ap_s(s->'credit'),
        'focus', case when jsonb_typeof(s->'focus') = 'object' then jsonb_build_object('x', public.ap_n(s->'focus'->'x'), 'y', public.ap_n(s->'focus'->'y')) end,
        'zoom', public.ap_n(s->'zoom'), 'bright', public.ap_n(s->'bright'), 'speed', public.ap_n(s->'speed'))
    when t = 'intro' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'asset', public.ap_s(s->'asset'))
    when t = 'heard' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'items', public.ap_lines(s->'items'))
    when t = 'home' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'label', public.ap_s(s->'label'), 'photos', public.ap_lines(s->'photos'),
        'details', (select coalesce(jsonb_agg(jsonb_build_array(d->0, d->1) order by i), '[]'::jsonb)
                      from jsonb_array_elements(case when jsonb_typeof(s->'details') = 'array' then s->'details' else '[]'::jsonb end) with ordinality as e(d, i)
                     where jsonb_typeof(d) = 'array' and jsonb_typeof(d->0) = 'string' and jsonb_typeof(d->1) = 'string'),
        'ad', case when jsonb_typeof(s->'ad') = 'object' and coalesce(s->'ad'->'ticked', 'true'::jsonb) = 'true'::jsonb
                   then jsonb_build_object('title', public.ap_s(s->'ad'->'title'), 'paras', public.ap_lines(s->'ad'->'paras')) end)
    when t = 'buyers' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'text', public.ap_s(s->'text'), 'tags', public.ap_lines(s->'tags'))
    when t = 'reviews' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'max', public.ap_n(s->'max'))
    -- 047: Before you sell: each recommendation's what to do (required), why, rough cost, who can do it and its tag, nothing else
    when t = 'prep' then jsonb_build_object('items', (select coalesce(jsonb_agg(jsonb_build_object('what', public.ap_s(q->'what'), 'why', public.ap_s(q->'why'), 'cost', public.ap_s(q->'cost'),
          'who', public.ap_s(q->'who'), 'tag', case when q->>'tag' = 'plan' then 'plan' else 'rec' end) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(q, i)
                  where jsonb_typeof(q) = 'object' and jsonb_typeof(q->'what') = 'string' and btrim(q->>'what') <> ''))
    -- 049: Key documents: each item's id, kind, title and what it points to (a standard document, a PDF on the property file, or an https
    -- link), nothing else; the two Real Estate Authority guides always there (public.ap_docs_items)
    when t = 'docs' then jsonb_build_object('items', public.ap_docs_items(s->'items'))
    -- 050: the closing panel: its four words (text only) and the proposed start date (a calendar date), nothing else
    when t = 'closer' then jsonb_build_object('heading', public.ap_s(s->'heading'), 'feeBlurb', public.ap_s(s->'feeBlurb'), 'button', public.ap_s(s->'button'), 'signoff', public.ap_s(s->'signoff'),
        'start', case when jsonb_typeof(s->'start') = 'string' and (s->>'start') ~ '^\d{4}-\d{2}-\d{2}$' then s->'start' end)
    else null end;
  if o is null then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('type', t) || o);
end $$;
