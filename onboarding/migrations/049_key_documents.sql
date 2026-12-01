-- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"). Builds on 048. Additive only: one new
-- table, three new functions, and three functions replaced with only what must change. No existing column, row, policy, trigger or
-- signed-record protection is changed, and no copy already sealed changes (a copy sealed before draws as it was sealed: the page reads
-- its look, and before look 7 there is no Key documents section).
--
-- A vendor-facing list of documents, each with a title Tim can rename and a Download or Open button: the Real Estate Authority's agency
-- agreement guide and sale and purchase guide (the same versioned files the agreement flow serves, onboarding/assets/guides, listed in
-- guides.json), Tim's sample agency agreement (onboarding/assets/agreement-v3.15-26102026.pdf, the same file the agreement PDFs are
-- built on), the marketing packages as a link (https://packages.dunnerstunner.co.nz), and any PDF from the property file Tim adds (the
-- existing repository and uploader, property_documents) or a link he types (https only). The two REA guides can be moved, never removed.
-- The list is kept with the set-up (setup.docs) and written into the sections as one section of type "docs".
--
--   ap_docs_items        (new) cleans a list: each item's id, kind (std, file or link), title (1 to 120 characters, a standard document's
--                        own title when blank) and what it points to (std: rea_agency, rea_sale, sample_agreement or packages; file: a
--                        document id; link: an https address and an id l-xxxx), at most 20, no repeats; no list at all is the standard
--                        four; the two REA guides are put back at the top if missing. The same rule as appraisal-core.js docsItems.
--   ap_docs_seal         (new) freezes a cleaned list at Send: a standard PDF by its versioned file name (the page passes the files it
--                        served, p_extras.stdDocs, checked by pattern; otherwise today's files), the packages by their address, a PDF on
--                        the property file by its path (only this property's, not removed, a PDF, a kind that may be shared; listed in
--                        paths so it is sealed by size and eTag and the vendor's short-lived link comes through repo-link exactly as for
--                        the photos; so only at a path repo-link serves, properties/<id>/docs or photos/<name>), a link as typed.
--                        Anything else is left out and listed for Tim.
--   appraisal_section_clean  (047's text) replaced with only: a "docs" section keeps its cleaned items.
--   appraisal_snapshot_build (047's text) replaced with only: an appraisal written from its set-up with no docs section gets the
--                        standard list at the end (as the live page draws it); the contact check reads a docs section's titles only (its
--                        links and ids are references, not wording); the list is frozen with ap_docs_seal; the content carries look 7.
--   appraisal_template_clean (048's text) replaced with only: a template keeps a docs list (standard documents and links only: a PDF
--                        belongs to one property's file), and "docs" is a block it may order.
--   appraisal_doc_opens  (new table) each time a vendor opens or downloads a document of their copy: who (their sign-in email), which
--                        item, its title, when. Tim reads it; nobody writes directly; rows never change or go.
--   vendor_appraisal_doc_open (new) records one open, for a signed-in person who may read that copy (appraisal_vendor_ok) and an item in
--                        it; never Tim's own (is_agent: nothing recorded); at most 60 an hour per person per copy.
-- Every new function sets its search_path; the helpers are callable by nobody, the vendor function by signed-in users only.

create function public.ap_docs_items(p jsonb) returns jsonb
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
revoke all on function public.ap_docs_items(jsonb) from public, anon, authenticated;

create function public.ap_docs_seal(p_items jsonb, p_property uuid, p_extras jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare it jsonb; items jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb; d record; sd jsonb; f text; v text;
begin
  for it in select x from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) x loop
    if it->>'kind' = 'std' and it->>'std' = 'packages' then
      items := items || jsonb_build_array(it || jsonb_build_object('url', 'https://packages.dunnerstunner.co.nz'));
    elsif it->>'kind' = 'std' then
      sd := case when jsonb_typeof(p_extras) = 'object' and jsonb_typeof(p_extras->'stdDocs') = 'object' and jsonb_typeof(p_extras->'stdDocs'->(it->>'std')) = 'object' then p_extras->'stdDocs'->(it->>'std') end;
      f := case when jsonb_typeof(sd->'file') = 'string' and (sd->>'file') ~ '^(guides/)?[A-Za-z0-9_-][A-Za-z0-9._-]{0,119}\.pdf$' and position('..' in sd->>'file') = 0
                 and ((it->>'std') in ('rea_agency', 'rea_sale')) = ((sd->>'file') like 'guides/%') then sd->>'file' end;
      v := case when f is not null and jsonb_typeof(sd->'version') = 'string' and length(btrim(sd->>'version')) between 1 and 40 then btrim(sd->>'version') end;
      if f is null then
        f := case it->>'std' when 'rea_agency' then 'guides/rea-agency-agreement-guide-2022-en.pdf' when 'rea_sale' then 'guides/rea-sale-purchase-guide-2022-en.pdf' else 'agreement-v3.15-26102026.pdf' end;
        v := case when (it->>'std') in ('rea_agency', 'rea_sale') then 'August 2022' end;
      end if;
      items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('file', f, 'version', v)));
    elsif it->>'kind' = 'link' then
      items := items || jsonb_build_array(it);
    elsif it->>'kind' = 'file' then
      select pd.* into d from public.property_documents pd where pd.id = (it->>'doc')::uuid and pd.property_id = p_property and pd.archived_at is null
         and pd.bucket = 'property-files' and pd.mime_type = 'application/pdf' and public.repo_shareable(pd.kind, pd.source)
         -- only where repo-link serves a vendor's file from (fn/repo_link_handler.ts PATH_RE), so their Download always works
         and pd.path ~ '^properties/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(docs|photos)/[A-Za-z0-9._-]{1,200}$';
      if found then
        items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('path', d.path, 'bytes', d.size_bytes)));
        paths := paths || jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', d.path));
      else
        left_out := left_out || jsonb_build_array(jsonb_build_object('what', 'document', 'title', it->>'title', 'why', 'It isn''t a PDF on the property file that can be shared any more.'));
      end if;
    end if;
  end loop;
  return jsonb_build_object('items', items, 'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.ap_docs_seal(jsonb, uuid, jsonb) from public, anon, authenticated;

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
    else null end;
  if o is null then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('type', t) || o);
end $$;

create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 043: the headings about the seller (Tim, 30 November 2026): an appraisal written from its set-up before then says "How I would
  -- sell it"; it is sealed with "Recommended marketing method", as its live page draws it (appraisal-core.js RENAMED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 046: the wording about the seller (Tim, 1 December 2026): the words the set-up wrote before then are sealed with the new words, as
  -- the live page draws them (appraisal-core.js REWORDED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case
        when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'my opinion of price'
          then jsonb_set(s, '{text}', to_jsonb('The price opinion'::text))
        when s->>'type' = 'para' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'whichever way you choose, you should know how each one works. my recommendation is marked.'
          then jsonb_set(s, '{text}', to_jsonb('Whichever way you choose, you should know how each one works. The recommended method is marked.'::text))
        when s->>'type' = 'list' and jsonb_typeof(s->'items') = 'array' and jsonb_array_length(s->'items') > 0
          then jsonb_set(s, '{items}', (select jsonb_agg(case when jsonb_typeof(it) = 'string' and lower(regexp_replace(it #>> '{}', '^\s+|\s+$', '', 'g')) = 'offers any time: i bring every one to you'
              then to_jsonb('Offers any time: every one is brought to you'::text) else it end order by j) from jsonb_array_elements(s->'items') with ordinality as q(it, j)))
        when s->>'type' = 'home' and lower(regexp_replace(coalesce(s->>'label', ''), '^\s+|\s+$', '', 'g')) = 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.'
          then jsonb_set(s, '{label}', to_jsonb('A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'::text))
        else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"): an appraisal written from its set-up with
  -- no list of its own gets the standard list (the two Real Estate Authority guides, the sample agency agreement and the marketing
  -- packages), at the end, as the live page draws it (appraisal-core.js docsDefault)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  -- 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept (appraisal-core.js REMETHOD)
  if coalesce(r.setup->>'v', '') <> '' and jsonb_typeof(flds->'method'->'text') = 'string' then
    x := btrim(flds->'method'->>'text');
    if x ~ '^I''d recommend a deadline sale, with offers due (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A deadline sale is recommended, ' || substr(x, length('I''d recommend a deadline sale, ') + 1);
    elsif x ~ '^I''d recommend a tender, closing (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A tender is recommended, ' || substr(x, length('I''d recommend a tender, ') + 1);
    elsif x ~ '^I''d recommend an auction (after the [a-z]+ open home|in (week|month) [0-9]+), while the first wave of buyers is at its strongest\.$' then
      x := 'An auction is recommended ' || substr(x, length('I''d recommend an auction ') + 1);
    elsif x ~ '^I''d recommend expressions of interest, closing (after the [a-z]+ open home|in (week|month) [0-9]+), so we can work with the best of the buyers on the terms\.$' then
      x := 'Expressions of interest are recommended, ' || substr(x, length('I''d recommend expressions of interest, ') + 1);
    elsif x = 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.' then
      x := 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.';
    else x := null; end if;
    if x is not null then flds := jsonb_set(flds, '{method,text}', to_jsonb(x)); end if;
    x := null;
  end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- 049: Key documents, frozen as they are now: a standard document by its versioned file on the site, a PDF on the property file by its
  -- path (sealed with the other files), a link as typed. A PDF that is no longer on the file, or can't be shared, is left out and listed.
  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if btrim(c.ad_text) <> '' then
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- Public monthly figures only, never market_sales.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
          'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at)) order by mm.month), '[]'::jsonb)
        into months from public.market_months mm
       where mm.area = marea and mm.month >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  -- 041: a header from the library: the byte-for-byte copy made at Send in the appraisal's own folder (ap_clip_copy), frozen by path, so
  -- a later change to the library never changes a sent copy. Not copied: left out, and listed for Tim.
  for x in select distinct s->>'clip' from jsonb_array_elements(secs) s
            where s->>'type' = 'header' and s->>'src' = 'clip' and (s->>'clip') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' loop
    cp := public.ap_clip_copy(r.id, x::uuid);
    if cp is null then
      left_out := left_out || jsonb_build_object('what', 'header', 'why', 'The header clip from your library couldn''t be copied into the appraisal.');
    else
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header',
        'bytes', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));
      paths := paths || jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path');
      if cp->>'still_path' is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', cp->>'still_path'); end if;
    end if;
  end loop;

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 7, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

create or replace function public.appraisal_template_clean(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb := jsonb_build_object('v', 1); k text; h jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return o; end if;
  foreach k in array array['note', 'priceWording', 'method', 'plan', 'plansOff', 'basis', 'dalmore'] loop
    if p ? k then o := o || jsonb_build_object(k, p->k); end if;
  end loop;
  if jsonb_typeof(p->'prep') = 'array' then
    select coalesce(jsonb_agg((select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(a.v) e where e.key in ('what', 'why', 'cost', 'who', 'tag')) order by a.n), '[]'::jsonb)
      into h from jsonb_array_elements(p->'prep') with ordinality as a(v, n) where jsonb_typeof(a.v) = 'object';
    o := o || jsonb_build_object('prep', h);
  end if;
  if jsonb_typeof(p->'words') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'words') e where e.key in ('price', 'sell', 'methods', 'methodsBlurb', 'plans', 'panelTitle', 'panel', 'closing');
    o := o || jsonb_build_object('words', h);
  end if;
  if jsonb_typeof(p->'order') = 'array' then
    select coalesce(jsonb_agg(a.v order by a.n), '[]'::jsonb) into h from jsonb_array_elements(p->'order') with ordinality as a(v, n)
     where jsonb_typeof(a.v) = 'string' and a.v #>> '{}' in ('letter', 'intro', 'heard', 'home', 'buyers', 'prep', 'price', 'sell', 'methods', 'plans', 'panel', 'reviews', 'closing', 'docs');
    o := o || jsonb_build_object('order', h);
  end if;
  if jsonb_typeof(p->'off') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'off') e where e.key in ('sell', 'methods', 'plans', 'panel');
    o := o || jsonb_build_object('off', h);
  end if;
  -- 049: Key documents: a template holds the standard documents and links only (a PDF belongs to one property's file)
  if jsonb_typeof(p->'docs') = 'array' then
    select coalesce(jsonb_agg(i order by n), '[]'::jsonb) into h from jsonb_array_elements(public.ap_docs_items(p->'docs')) with ordinality as a(i, n) where i->>'kind' <> 'file';
    o := o || jsonb_build_object('docs', h);
  end if;
  if p ? 'header' then o := o || jsonb_build_object('header', 'claude'); end if;
  if jsonb_typeof(p->'headerOpt') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'headerOpt') e where e.key in ('clip', 'focus', 'zoom', 'bright', 'speed');
    o := o || jsonb_build_object('headerOpt', h);
  end if;
  if p ? 'reviews' then o := o || jsonb_build_object('reviews', jsonb_build_object('on', coalesce(p->'reviews'->>'on', '') = 'true')); end if;
  if p ? 'home' then o := o || jsonb_build_object('home', jsonb_build_object('on', coalesce(p->'home'->>'on', '') = 'true')); end if;
  return o;
end $$;
revoke all on function public.appraisal_template_clean(jsonb) from public, anon, authenticated;

-- what a vendor opened: one row per open or download of a document in their copy
create table public.appraisal_doc_opens (
  id bigint generated always as identity primary key,
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  item text not null check (item ~ '^[a-z0-9_-]{1,40}$'),
  title text not null check (length(title) between 1 and 200),
  actor text not null check (length(actor) between 3 and 254),
  at timestamptz not null default now()
);
create index appraisal_doc_opens_chain_idx on public.appraisal_doc_opens (chain_id, at);
create index appraisal_doc_opens_actor_idx on public.appraisal_doc_opens (snapshot_id, actor, at);
alter table public.appraisal_doc_opens enable row level security;
create policy appraisal_doc_opens_agent_read on public.appraisal_doc_opens for select to authenticated using (public.is_agent());
revoke all on table public.appraisal_doc_opens from public, anon;
revoke insert, update, delete, truncate, trigger, references on table public.appraisal_doc_opens from authenticated;
grant select on table public.appraisal_doc_opens to authenticated;
grant all on table public.appraisal_doc_opens to service_role;
create trigger appraisal_doc_opens_kept before update or delete on public.appraisal_doc_opens for each row execute function public.guard_appraisal_kept();

-- records that the signed-in vendor opened one document of a copy they may read. Tim's own opens are never recorded. Returns {logged}.
create function public.vendor_appraisal_doc_open(p_snapshot uuid, p_item text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); ttl text;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  if public.is_agent() then return jsonb_build_object('logged', false); end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select i->>'title' into ttl from jsonb_array_elements(coalesce(s.content->'sections', '[]'::jsonb)) sec, jsonb_array_elements(case when jsonb_typeof(sec->'items') = 'array' then sec->'items' else '[]'::jsonb end) i
   where sec->>'type' = 'docs' and i->>'id' = p_item limit 1;
  if ttl is null then raise exception 'Not found'; end if;
  if (select count(*) from public.appraisal_doc_opens o where o.snapshot_id = s.id and o.actor = em and o.at > now() - interval '1 hour') >= 60 then
    return jsonb_build_object('logged', false);
  end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor) values (s.id, s.chain_id, s.property_id, p_item, left(ttl, 200), em);
  return jsonb_build_object('logged', true);
end $$;
revoke all on function public.vendor_appraisal_doc_open(uuid, text) from public, anon;
grant execute on function public.vendor_appraisal_doc_open(uuid, text) to authenticated;
