-- 053: item 2B (Tim, 2 December 2026, 6:41am): a softer standard blurb on the closing panel (look 10), and filling in Your priorities
-- together with Tim, in presenting mode.
--
-- 1. The closing panel's standard blurb is softer. Only the standard words change: Tim's own blurb and every sealed copy keep their words.
--    ap_blurb_old() and ap_blurb_new() hold the two standard blurbs. appraisal_snapshot_build (replaced) seals look 10, and a closing panel
--    still holding the earlier standard blurb word for word takes the new one at Send. Templates, and appraisals not yet sent, whose
--    set-up holds the earlier standard blurb word for word take the new one (a small data update below). Edited blurbs are left alone.
--    A copy sealed at look 8 or 9 is never touched, and the page draws its earlier standard blurb where it holds none (appraisal-core.js).
-- 2. In "Present on screen" the closing panel's button asks "Who's answering?": one of the owners on the property file, or "All of us
--    together". Tim saves each answer for that person, marked as answered with Tim in person (value.with_tim; recorded_by Tim). Agent-only
--    security-definer functions: agent_priorities_people, agent_priorities_together_read, agent_priorities_in_person_save,
--    agent_priorities_in_person_finish. "All of us together" is a shared set (together = true) belonging to exactly the owners on file
--    when it was made (members, never changed); a different group of owners makes a new one. Privacy as 050: each owner reads only their
--    own answers, or a shared set they are in while they are still an owner (qa_priorities_mine, replaced; and a permissive policy, as a
--    shared set has no contact record). Each person's own in-person answers feed Tim's suggestions
--    (appraisal_priorities_inputs and appraisal_priorities_suggest_save, replaced: kind in_person).
-- Additive: new columns with defaults, new functions, one new policy; the replaced functions keep every earlier rule. No signed record,
-- signature, fingerprint, trigger or sealed copy changes.

create or replace function public.ap_blurb_old() returns text language sql immutable set search_path = public as $$
  select 'Until you''ve decided who you want representing you, the fee can wait. The right agent is the one you feel confident will get you the best result, and that matters far more than who quotes the lowest number. The way an agent negotiates their own fee says a lot about how they''ll negotiate your price. When you''ve made your choice, we''ll sit down together and agree on a fee that suits your situation. Because this is an important decision, it''s made with all owners present and confirmed in writing.'::text
$$;
create or replace function public.ap_blurb_new() returns text language sql immutable set search_path = public as $$
  select 'Until you''ve decided who you''d like to represent you, the fee can wait. The right agent is the one you trust to get you the best result, and that matters far more than who quotes the lowest number. When you''re ready to list, we''ll sit down together and talk it through properly. It''s an important decision, so it''s made with all owners present and confirmed in writing.'::text
$$;
revoke all on function public.ap_blurb_old() from public, anon, authenticated;
revoke all on function public.ap_blurb_new() from public, anon, authenticated;

-- templates and unsent appraisals still holding the earlier standard blurb word for word take the new one (set-up, and the written
-- closing panel of an unsent appraisal); anything Tim edited is left alone
update public.appraisal_templates set setup = jsonb_set(setup, '{closer,feeBlurb}', to_jsonb(public.ap_blurb_new()))
 where jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old();
update public.appraisal_views set setup = jsonb_set(setup, '{closer,feeBlurb}', to_jsonb(public.ap_blurb_new()))
 where status is distinct from 'sent' and jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old();
update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new())) else s end order by i) from jsonb_array_elements(v.sections) with ordinality as e(s, i))
 where v.status is distinct from 'sent' and jsonb_typeof(v.sections) = 'array'
   and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old());

-- 053: appraisal_snapshot_build (replaced): look 10, and the earlier standard blurb sealed as the new one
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
  -- 050: the closing panel (Tim, 1 December 2026): an appraisal written from its set-up with none gets the panel with the standard words,
  -- last, as the live page draws it (appraisal-core.js CLOSER)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  -- 053: the softer standard blurb (Tim, 2 December 2026): a closing panel still holding the earlier standard blurb word for word takes the
  -- new one; Tim's own words are kept. A copy sealed before (look 8 or 9) is never touched.
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new())) else s end order by i), '[]'::jsonb) into secs
    from jsonb_array_elements(secs) with ordinality as e(s, i);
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 10, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

-- ═══════════════ 2. Your priorities, answered with Tim in person ═══════════════
alter table public.appraisal_priorities add column together boolean not null default false;   -- "All of us together": a shared set
-- a shared set's owners (their emails, sorted): exactly the owners on file when it was made, never changed. A different group of owners
-- makes a new shared set (its email is 'together:' and a hash of the group), so nobody joins or stays in a set they weren't part of.
alter table public.appraisal_priorities add column members text[] not null default '{}'::text[];
alter table public.appraisal_priorities add column with_tim_at timestamptz;   -- last answered with Tim in person
alter table public.appraisal_priorities add column with_tim_by text;
alter table public.appraisal_priorities add constraint appraisal_priorities_together_ck
  check (together = (email like 'together:%') and (together or cardinality(members) = 0) and (not together or cardinality(members) between 1 and 20) and cardinality(members) <= 20);
-- a shared set's members never change
create or replace function public.guard_pri_members() returns trigger language plpgsql set search_path = public as $$
begin
  if new.members is distinct from old.members or new.together is distinct from old.together or new.email is distinct from old.email then
    raise exception 'A shared set''s owners never change';
  end if;
  return new;
end $$;
revoke all on function public.guard_pri_members() from public, anon, authenticated;
create trigger appraisal_priorities_members_kept before update on public.appraisal_priorities for each row execute function public.guard_pri_members();

-- an answer in a few words (for Tim's suggestions: what they said in person)
create or replace function public.ap_pri_words(v jsonb) returns text language sql immutable set search_path = public as $$
  select concat_ws('. ', nullif(v->>'choice', ''), nullif(v->>'date', ''), case when v->'ticked' = 'true'::jsonb then 'Ticked' end, nullif(v->>'text', ''))
$$;
revoke all on function public.ap_pri_words(jsonb) from public, anon, authenticated;

-- the owners on this appraisal's property file with an email, as Tim may choose them: [{email, name, contact_id}]
create or replace function public.ap_pri_owners(p_property uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('email', o.em, 'name', o.nm, 'contact_id', o.cid) order by o.pos), '[]'::jsonb) from (
    select distinct on (lower(btrim(pp.email))) lower(btrim(pp.email)) as em, coalesce(nullif(btrim(pp.pref_name), ''), nullif(btrim(pp.legal_name), ''), lower(btrim(pp.email))) as nm,
      coalesce(pp.contact_id, (select pl.contact_id from public.person_links pl where pl.source = 'property_people' and pl.source_id = pp.id limit 1)) as cid, pp.position as pos
      from public.property_people pp where pp.property_id = p_property and pp.role = 'owner' and btrim(pp.email) like '%_@_%'
     order by lower(btrim(pp.email)), pp.position) o
$$;
revoke all on function public.ap_pri_owners(uuid) from public, anon, authenticated;

-- the appraisal Tim is presenting: its chain (the first version's id) and property
create or replace function public.ap_pri_view(p_appraisal uuid) returns public.appraisal_views
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views;
begin
  select * into v from public.appraisal_views where id = p_appraisal;
  if v.id is null or v.property_id is null then raise exception 'Not found'; end if;
  return v;
end $$;
revoke all on function public.ap_pri_view(uuid) from public, anon, authenticated;
create or replace function public.ap_pri_chain(p_appraisal uuid) returns uuid language sql stable security definer set search_path = public as $$
  select coalesce((select chain_id from public.appraisal_versions where appraisal_id = p_appraisal), p_appraisal)
$$;
revoke all on function public.ap_pri_chain(uuid) from public, anon, authenticated;

-- the current owners with an email (sorted), and the key of their shared set on this chain: 'together:' and a hash of the group
create or replace function public.ap_pri_group(p_property uuid) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(o->>'email' order by o->>'email'), '{}') from jsonb_array_elements(public.ap_pri_owners(p_property)) o
$$;
revoke all on function public.ap_pri_group(uuid) from public, anon, authenticated;
create or replace function public.ap_pri_group_key(p_property uuid) returns text language sql stable security definer set search_path = public as $$
  select 'together:' || md5(array_to_string(public.ap_pri_group(p_property), ','))
$$;
revoke all on function public.ap_pri_group_key(uuid) from public, anon, authenticated;

-- Tim's choice of who is answering: an owner's email on the property file, or 'together' (the owners on file now, as one group)
create or replace function public.ap_pri_who(p_property uuid, p_who text) returns text
language plpgsql stable security definer set search_path = public as $$
declare w text := lower(btrim(coalesce(p_who, '')));
begin
  if w = 'together' then
    if cardinality(public.ap_pri_group(p_property)) = 0 then raise exception 'No owner on the property file has an email yet'; end if;
    return public.ap_pri_group_key(p_property);
  end if;
  if w <> '' and exists (select 1 from jsonb_array_elements(public.ap_pri_owners(p_property)) o where o->>'email' = w) then return w; end if;
  raise exception 'Choose who is answering';
end $$;
revoke all on function public.ap_pri_who(uuid, text) from public, anon, authenticated;

-- the row for that person (or the shared set) on this appraisal's chain, made or refreshed; marked as answered with Tim in person
create or replace function public.ap_pri_row_tim(v public.appraisal_views, w text, st jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare rid uuid; cid uuid; mem text[] := '{}'; ch uuid := public.ap_pri_chain(v.id); sn uuid; tim text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if w like 'together:%' then
    mem := public.ap_pri_group(v.property_id);
    if w <> public.ap_pri_group_key(v.property_id) then raise exception 'Choose who is answering'; end if;
  else
    select nullif(o->>'contact_id', '')::uuid into cid from jsonb_array_elements(public.ap_pri_owners(v.property_id)) o where o->>'email' = w;
  end if;
  select id into sn from public.appraisal_snapshots where appraisal_id = v.id;
  insert into public.appraisal_priorities as a (chain_id, property_id, snapshot_id, email, contact_id, qset, started_at, updated_at, together, members, with_tim_at, with_tim_by)
    values (ch, v.property_id, sn, w, cid, st, now(), now(), w like 'together:%', mem, now(), tim)
  on conflict (chain_id, email) do update set qset = excluded.qset, contact_id = coalesce(a.contact_id, excluded.contact_id), snapshot_id = coalesce(excluded.snapshot_id, a.snapshot_id),
    started_at = coalesce(a.started_at, now()), updated_at = now(), with_tim_at = now(), with_tim_by = excluded.with_tim_by
  returning id into rid;
  return rid;
end $$;
revoke all on function public.ap_pri_row_tim(public.appraisal_views, text, jsonb) from public, anon, authenticated;

-- ═══════════════ Tim's functions (presenting mode) ═══════════════
-- who may answer: the owners with an email (name and email only), and whether each (and the shared set) has answers already
create or replace function public.agent_priorities_people(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal);
  return jsonb_build_object('people', (select coalesce(jsonb_agg(jsonb_build_object('email', o->>'email', 'name', o->>'name',
      'started', exists (select 1 from public.appraisal_priorities r where r.chain_id = public.ap_pri_chain(v.id) and r.email = o->>'email' and r.started_at is not null))), '[]'::jsonb)
      from jsonb_array_elements(public.ap_pri_owners(v.property_id)) o),
    'together_started', exists (select 1 from public.appraisal_priorities r where r.chain_id = public.ap_pri_chain(v.id) and r.email = public.ap_pri_group_key(v.property_id) and r.started_at is not null));
end $$;
revoke all on function public.agent_priorities_people(uuid) from public, anon;
grant execute on function public.agent_priorities_people(uuid) to authenticated;

-- the set and that person's answers so far (so Tim can carry on where they were): {set, answers, finished}
create or replace function public.agent_priorities_together_read(p_appraisal uuid, p_who text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views; w text; r public.appraisal_priorities; ans jsonb := '{}'::jsonb; st jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  select * into r from public.appraisal_priorities where chain_id = public.ap_pri_chain(v.id) and email = w;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
  end if;
  st := public.ap_pri_for(v.id);
  return jsonb_build_object('set', jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i))),
    'answers', ans, 'finished', r.finished_at is not null);
end $$;
revoke all on function public.agent_priorities_together_read(uuid, text) from public, anon;
grant execute on function public.agent_priorities_together_read(uuid, text) to authenticated;

-- saves one answer for the person Tim chose (or the shared set), marked as answered with Tim in person. Returns {saved, at}.
create or replace function public.agent_priorities_in_person_save(p_appraisal uuid, p_who text, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; w text; st jsonb; q jsonb; a jsonb; rid uuid; cid uuid; pos int; tim text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  st := public.ap_pri_for(v.id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  a := public.ap_pri_answer(q, p_value - 'confirmed' - 'from_suggestion');
  if a is null then raise exception 'Add an answer first'; end if;
  a := a || jsonb_build_object('with_tim', true);
  rid := public.ap_pri_row_tim(v, w, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as x (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, v.property_id, cid, a, 'appraisal_priorities', rid, true, tim)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(x.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  return jsonb_build_object('saved', true, 'at', now());
end $$;
revoke all on function public.agent_priorities_in_person_save(uuid, text, text, jsonb) from public, anon;
grant execute on function public.agent_priorities_in_person_save(uuid, text, text, jsonb) to authenticated;

-- they reached the end with Tim: finished, and already seen (Tim was there, so nothing goes on Needs you). Returns {finished}.
create or replace function public.agent_priorities_in_person_finish(p_appraisal uuid, p_who text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; w text; rid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  rid := public.ap_pri_row_tim(v, w, public.ap_pri_for(v.id));
  update public.appraisal_priorities set finished_at = coalesce(finished_at, now()), seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, auth.jwt()->>'email') where id = rid;
  return jsonb_build_object('finished', true);
end $$;
revoke all on function public.agent_priorities_in_person_finish(uuid, text) from public, anon;
grant execute on function public.agent_priorities_in_person_finish(uuid, text) to authenticated;

-- ═══════════════ privacy (050's rules, with the shared set) ═══════════════
-- qa_priorities_mine (replaced): the person who gave the answers, or one of a shared set's owners who is STILL an owner of the property
-- (someone removed loses access at once; someone added later was never in an earlier set)
create or replace function public.qa_priorities_mine(p_ref uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_ref is not null and coalesce(auth.jwt()->>'email', '') <> ''
     and exists (select 1 from public.appraisal_priorities r where r.id = p_ref
       and (r.email = lower(auth.jwt()->>'email')
         or (r.together and lower(auth.jwt()->>'email') = any(r.members)
             and exists (select 1 from public.property_people pp where pp.property_id = r.property_id and pp.role = 'owner' and lower(btrim(pp.email)) = lower(auth.jwt()->>'email')))))
$$;
revoke all on function public.qa_priorities_mine(uuid) from public, anon;
grant execute on function public.qa_priorities_mine(uuid) to authenticated;
-- a shared set has no contact record, so qa_vendor (028) never lets its owners read it: this lets each owner in it read it (the
-- restrictive qa_answers_priorities_own still applies to everyone)
create policy qa_answers_priorities_shared on public.qa_answers for select to authenticated
  using (source = 'appraisal_priorities' and by_vendor and public.qa_priorities_mine(source_ref));

-- 053: appraisal_priorities_inputs (replaced): adds each person's own in-person answers (kind in_person)
create or replace function public.appraisal_priorities_inputs(p_chain uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views; sn public.appraisal_snapshots; em text; ems text[] := '{}'; out jsonb := '[]'::jsonb; src jsonb; heard jsonb; st jsonb;
begin
  select * into v from public.appraisal_views where id = p_chain;
  if v.id is null or v.property_id is null then raise exception 'Not found'; end if;
  select * into sn from public.appraisal_snapshots where chain_id = p_chain order by version desc limit 1;
  if sn.id is not null then
    select coalesce(array_agg(lower(r->>'email')), '{}') into ems from jsonb_array_elements(sn.recipients) r;
    select coalesce(jsonb_agg(l), '[]'::jsonb) into heard from jsonb_array_elements(sn.content->'sections') x, jsonb_array_elements(case when jsonb_typeof(x->'items') = 'array' then x->'items' else '[]'::jsonb end) l
     where x->>'type' = 'heard' and jsonb_typeof(l) = 'string';
    st := public.ap_pri_for(sn.appraisal_id);
  else
    select coalesce(array_agg(distinct lower(pp.email)), '{}') into ems from public.property_people pp where pp.property_id = v.property_id and pp.role in ('owner', 'contact') and pp.email <> '';
    select coalesce(jsonb_agg(l), '[]'::jsonb) into heard from jsonb_array_elements(v.sections) x, jsonb_array_elements(public.ap_lines(x->'items')) l where x->>'type' = 'heard';
    st := public.ap_pri_for(v.id);
  end if;
  foreach em in array ems loop
    select coalesce(jsonb_agg(jsonb_build_object('kind', a.source, 'question', q.text, 'text', left(case when jsonb_typeof(a.value) = 'string' then a.value #>> '{}' else a.value::text end, 1500)) order by q.position, a.answered_at), '[]'::jsonb) into src
      from public.qa_answers a join public.qa_questions q on q.key = a.question_key
     where a.property_id = v.property_id and a.by_vendor and q.vendor_visible and a.source in ('questionnaire', 'appointment_confirmation', 'quiet_list_seller_form')
       and ((a.source = 'questionnaire' and exists (select 1 from public.prelistings pl where pl.id = a.source_ref and lower(pl.contact_email) = em))
         or (a.source <> 'questionnaire' and lower(coalesce(a.recorded_by, '')) = em));
    -- 053: what this person answered with Tim in person (their own row only, never a set answered together)
    src := src || (select coalesce(jsonb_agg(jsonb_build_object('kind', 'in_person', 'question', coalesce(a.value->>'q', q.text), 'text', left(public.ap_pri_words(a.value), 1500)) order by q.position, a.answered_at), '[]'::jsonb)
      from public.qa_answers a join public.appraisal_priorities r on r.id = a.source_ref left join public.qa_questions q on q.key = a.question_key
     where a.source = 'appraisal_priorities' and a.value->'with_tim' = 'true'::jsonb and r.chain_id = p_chain and r.email = em and not r.together);
    src := src || (select coalesce(jsonb_agg(jsonb_build_object('kind', 'heard', 'question', 'What I heard from you', 'text', left(h #>> '{}', 1500))), '[]'::jsonb) from jsonb_array_elements(heard) h);
    out := out || jsonb_build_array(jsonb_build_object('email', em, 'set', st, 'sources', (select coalesce(jsonb_agg(x || jsonb_build_object('n', i) order by i), '[]'::jsonb) from jsonb_array_elements(src) with ordinality as e(x, i))));
  end loop;
  return out;
end $$;
revoke all on function public.appraisal_priorities_inputs(uuid) from public, anon, authenticated;
grant execute on function public.appraisal_priorities_inputs(uuid) to service_role;

-- 053: appraisal_priorities_suggest_save (replaced): a suggestion may rest on an in-person answer too
create or replace function public.appraisal_priorities_suggest_save(p_chain uuid, p_email text, p_suggestions jsonb, p_model text) returns integer
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; sn public.appraisal_snapshots; em text := lower(btrim(coalesce(p_email, ''))); st jsonb; keep jsonb := '{}'::jsonb; k text; x jsonb; q jsonb; a jsonb; srcs jsonb; n int := 0; rid uuid; old jsonb;
begin
  select * into v from public.appraisal_views where id = p_chain;
  if v.id is null or v.property_id is null or em = '' then raise exception 'Not found'; end if;
  if jsonb_typeof(p_suggestions) is distinct from 'object' or length(p_suggestions::text) > 50000 then raise exception 'Bad suggestions'; end if;
  select * into sn from public.appraisal_snapshots where chain_id = p_chain order by version desc limit 1;
  st := public.ap_pri_for(coalesce(sn.appraisal_id, v.id));
  select suggestions into old from public.appraisal_priorities where chain_id = p_chain and email = em;
  select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into keep from jsonb_each(coalesce(old, '{}'::jsonb)) e where e.value->'shown' = 'true'::jsonb;
  for k, x in select e.key, e.value from jsonb_each(p_suggestions) e loop
    continue when keep ? k;
    select e into q from jsonb_array_elements(st->'qs') e where e->>'key' = k and e->'off' is distinct from 'true'::jsonb;
    continue when q is null;
    a := public.ap_pri_answer(q, x->'answer'); continue when a is null;
    a := a - 'q' - 'type' - 'confirmed' - 'from_suggestion';
    select coalesce(jsonb_agg(jsonb_build_object('kind', y->>'kind', 'question', left(coalesce(y->>'question', ''), 300), 'text', left(coalesce(y->>'text', ''), 500))), '[]'::jsonb) into srcs
      from jsonb_array_elements(case when jsonb_typeof(x->'sources') = 'array' then x->'sources' else '[]'::jsonb end) y
     where y->>'kind' in ('questionnaire', 'appointment_confirmation', 'quiet_list_seller_form', 'heard', 'in_person');
    continue when jsonb_array_length(srcs) = 0;   -- a suggestion with nothing the vendor said behind it is never kept
    keep := keep || jsonb_build_object(k, jsonb_build_object('answer', a, 'sources', srcs, 'shown', false, 'at', now()));
    n := n + 1;
  end loop;
  insert into public.appraisal_priorities as r (chain_id, property_id, snapshot_id, email, qset, suggestions, suggested_at, suggest_model)
    values (p_chain, v.property_id, sn.id, em, st, keep, now(), left(coalesce(p_model, ''), 80))
  on conflict (chain_id, email) do update set suggestions = excluded.suggestions, suggested_at = now(), suggest_model = excluded.suggest_model, updated_at = now();
  return n;
end $$;
revoke all on function public.appraisal_priorities_suggest_save(uuid, text, jsonb, text) from public, anon, authenticated;
grant execute on function public.appraisal_priorities_suggest_save(uuid, text, jsonb, text) to service_role;
