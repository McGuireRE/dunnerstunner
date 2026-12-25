-- 086 (provisional number, not applied): "Your campaign" (CAMPAIGN-PAGE-PLAN.md, job 2c). Look 13.
--
-- One new table, and only for the calendar link (section 5 of the plan). Everything else is kept where the portal already keeps it:
--   qa_answers.value.comment        a short comment beside an answer to a Your priorities question (up to 500 letters). ap_pri_answer
--                               keeps it, so it is saved by the same functions as the answer (the seller's own, and Tim's in person).
--   property_timelines              three columns, one set for each round of owners: campaign_package (the marketing package chosen
--                               before an agreement: the same shape as the agreement's own campaign, prices never copied from the
--                               price list), campaign_shared_at and campaign_shared_by ("Share the campaign with them").
--   timeline_templates.part         which picker on Your campaign a template belongs to: prep, photos, market, settle, or none.
--   appraisal_events                one new kind, answer_changed: a seller changed an answer Tim already had. The question only, never
--                               the answer. The existing five-minute job sends the email, ten minutes after the first change.
--
--   campaign_calendars (new)        the calendar link's key, one for each shared campaign: 256 random bits (018's offer_token). The key itself is
--                               kept, not its hash, because Tim and the sellers must be able to open or copy the link again, and a hash can't
--                               be turned back. What the key opens is in this same database, so a hash would guard nothing more. Its own table,
--                               not a column, because property_timelines is read whole by Tim's screens and by Undo. Nobody can read the
--                               table, the service role included: the key comes out only through campaign_seller_view (Tim, and this
--                               round's sellers while it is shared) and agent_campaign_calendar_new. It is made on sharing and deleted
--                               when sharing stops, so a link once switched off never works again. It is never in an event or an error.
--
-- Replaced, each checked against the live function's fingerprint first, so a function that has moved on since stops the migration:
--   ap_pri_answer (050)             keeps the comment; a comment on its own is an answer too.
--   vendor_priorities_read (050)    also gives "shared" (what they answered together with Tim, where that is newer than their own),
--                               "places" (where each question's box sits) and "campaign" (the home, once its campaign is shared).
--   vendor_priorities_save (050)    notes a changed answer. A first answer, or finishing it off within ten minutes, is not a change.
--   appraisal_doc_opens_due (051)   also names the people whose changed answers are due an email (same shape, so 052's job is untouched).
--   appraisal_snapshot_build (066)  seals look 13, and the closing panel's earlier standard button as the new one.
--   timeline_state (075)            leaves the three new columns out, so sharing or a package never spoils an Undo.
--   vendor_timelines_mine (073)     says whether the campaign is shared.
--
-- Nothing signed or sealed changes: no agreement, signature, fingerprint or trigger, and no sent appraisal. Fees and prices: the seller's
-- answer (campaign_seller_view) names what is in the package and never a price.

set local lock_timeout = '5s';

do $$ declare r record; begin
  for r in select * from (values
      ('ap_pri_answer', 'd77108c9162e4a41ad4c054403804405'), ('vendor_priorities_read', 'db16824ad70e1cfe15d4eb8d77e91513'),
      ('vendor_priorities_save', '85489d214f034c283c3af68995abc715'), ('appraisal_doc_opens_due', '49cc44f078962ddb6e103c003193f8f5'),
      ('appraisal_snapshot_build', 'bb41358252ce784cfe3170b08ba02de8'), ('timeline_state', 'd6b7e7f80c16469ded7cd24f2051c308'),
      ('vendor_timelines_mine', '42921ff229b3a422f09ad5c99fa2bc17')) v(fn, want) loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regproc)) is distinct from r.want then raise exception '% has changed since this was written, so nothing was applied', r.fn; end if;
  end loop;
end $$;

-- ── 1. The closing panel's standard button ─────────────────────────────────────
create function public.ap_closer_button_old() returns text language sql immutable set search_path = public as $$ select 'You''re my preferred agent, let''s talk'::text $$;
create function public.ap_closer_button_new() returns text language sql immutable set search_path = public as $$ select 'Let''s plan your campaign'::text $$;
revoke all on function public.ap_closer_button_old(), public.ap_closer_button_new() from public, anon, authenticated;

-- templates, and appraisals not yet sent, still holding the earlier standard button word for word take the new one (053's way with the
-- blurb); anything Tim wrote himself is left alone
update public.appraisal_templates set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where status is distinct from 'sent' and jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new())) else s end order by i) from jsonb_array_elements(v.sections) with ordinality as e(s, i))
 where v.status is distinct from 'sent' and jsonb_typeof(v.sections) = 'array'
   and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old());

-- 066's text, with the new look and the button
create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int; dom int; dat date;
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
  -- 086: the closing panel's button (Tim, 24 December 2026): one still holding the earlier standard words word for word takes the new ones;
  -- Tim's own words are kept. A copy sealed before (look 12 or below) is never touched, and keeps its button and what it opens
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new())) else s end order by i), '[]'::jsonb) into secs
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
  -- 065: sold and for-context homes first, then the homes for sale now (listed), each group in Tim's order (position, created_at, id),
  -- as the page draws them from look 11 ("Recent sales", then "For sale now", numbered straight through)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by (status = 'listed'), position, created_at, id loop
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
    -- 065: a home for sale carries its days on the market FIXED at sealing, so the copy never changes as days pass: Tim's typed figure,
    -- else from the listing date to the appraisal's date (prepared_on, or today in New Zealand when it has none), never negative; with
    -- the date it was counted to (days_at). Neither known: neither is sealed.
    dom := null; dat := null;
    if c.status = 'listed' then
      dat := coalesce(r.prepared_on, (now() at time zone 'Pacific/Auckland')::date);
      dom := coalesce(c.days_on_market, case when c.listed_on is not null then greatest(0, dat - c.listed_on) end);
      if dom is null then dat := null; end if;
    end if;
    -- 066: where Tim set their home against this one (compare_step, -3 to 3) goes with the wording only: sealed only when the wording
    -- itself is (ticked, not empty, passed both checks) and the step is set, so the tag and the words a vendor reads always go together.
    -- The reason chips Tim tapped (compare_lifted, compare_held) are his alone: never sealed. The key list below is explicit on
    -- purpose, so a column added to appraisal_comps never reaches a vendor by itself; keep it explicit.
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'days_on_market', dom, 'days_at', dat,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null,
      'compare_step', case when cmp is not null then c.compare_step end, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- 064: the months come through market_report_months, the same reader Tim's draft page uses. The stored monthly figures, plus, where a
  -- month has none of its own, the middle half of sales and the price bands worked out from the Sales library's home sales: monthly
  -- totals only, never an individual sale or address.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(e order by e->>'month'), '[]'::jsonb) into months
        from jsonb_array_elements(public.market_report_months(marea)) e
       where (e->>'month')::date >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 13, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;

-- ── 2. An answer's comment, and what they answered together ────────────────────
create or replace function public.ap_pri_answer(q jsonb, v jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb; t text; c text;
begin
  if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(v) is distinct from 'object' then return null; end if;
  o := jsonb_build_object('q', q->>'text', 'type', q->>'type');
  t := case when jsonb_typeof(v->'text') = 'string' then btrim(v->>'text') else '' end;
  if length(t) > 2000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  if t <> '' then o := o || jsonb_build_object('text', t); end if;
  if q->>'type' = 'choice' and jsonb_typeof(v->'choice') = 'string' and (q->'choices') ? (v->>'choice') then o := o || jsonb_build_object('choice', v->>'choice'); end if;
  if q->>'type' = 'date' and jsonb_typeof(v->'date') = 'string' and (v->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then
    begin perform (v->>'date')::date; o := o || jsonb_build_object('date', v->>'date'); exception when others then null; end;
  end if;
  if q->>'type' = 'tick' and v->'ticked' = 'true'::jsonb then o := o || jsonb_build_object('ticked', true); end if;
  c := case when jsonb_typeof(v->'comment') = 'string' then btrim(v->>'comment') else '' end;   -- 086
  if length(c) > 500 then raise exception 'Keep the comment under 500 characters'; end if;
  if c <> '' then o := o || jsonb_build_object('comment', c); end if;
  if not (o ? 'text' or o ? 'choice' or o ? 'date' or o ? 'ticked' or o ? 'comment') then return null; end if;
  if v->'confirmed' = 'true'::jsonb then o := o || jsonb_build_object('confirmed', true);
  elsif v->'from_suggestion' = 'true'::jsonb then o := o || jsonb_build_object('from_suggestion', true); end if;
  return o;
end $$;

-- the shared sets on this appraisal this person is in, while they are still an owner (qa_priorities_mine's own rule). Internal
create function public.ap_pri_shared(p_chain uuid, p_email text) returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(r.id), '{}') from public.appraisal_priorities r where r.chain_id = p_chain and r.together and p_email <> '' and p_email = any (r.members)
    and exists (select 1 from public.property_people pp where pp.property_id = r.property_id and pp.role = 'owner' and lower(btrim(pp.email)) = p_email)
$$;
revoke all on function public.ap_pri_shared(uuid, text) from public, anon, authenticated;

-- where on the appraisal page each question's box sits (qa-core.js's placeOf, the same rule): heard (under What I heard from you), price
-- (under the price), campaign (under the campaign length and method) or close (the closing panel). The place only, never the triangle
create function public.ap_pri_places(p_set jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(q->>'key', case when q->>'key' = 'pri_deciders' then 'heard' when q->>'key' = 'pri_most_or_sooner' then 'price' when q->>'key' = 'pri_ready' then 'campaign'
      when q->>'key' = 'pri_met_all' then 'close' when q->>'counts' = 'motivation' then 'heard' when q->>'counts' = 'price' then 'price' when q->>'counts' = 'time' then 'campaign' else 'close' end), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_set->'qs') = 'array' then p_set->'qs' else '[]'::jsonb end) q where q->>'key' is not null
$$;
revoke all on function public.ap_pri_places(jsonb) from public, anon, authenticated;

-- 050's, and "places" (where each box sits) and "shared": the answers they gave together with Tim, where they are newer than their own (or they have none of their own)
create or replace function public.vendor_priorities_read(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); r public.appraisal_priorities; ans jsonb := '{}'::jsonb; sug jsonb := '{}'::jsonb; sh jsonb;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select * into r from public.appraisal_priorities where chain_id = s.chain_id and email = em;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
  end if;
  select coalesce(jsonb_object_agg(z.question_key, z.value), '{}'::jsonb) into sh from (
    select distinct on (a.question_key) a.question_key, a.value, a.answered_at from public.qa_answers a
     where a.source = 'appraisal_priorities' and a.source_ref = any (public.ap_pri_shared(s.chain_id, em)) order by a.question_key, a.answered_at desc) z
   where not exists (select 1 from public.qa_answers o where o.source = 'appraisal_priorities' and o.source_ref = r.id and o.question_key = z.question_key and o.answered_at >= z.answered_at);
  if r.id is not null then
    select coalesce(jsonb_object_agg(e.key, e.value->'answer'), '{}'::jsonb) into sug from jsonb_each(r.suggestions) e
     where e.value->'shown' = 'true'::jsonb and jsonb_typeof(e.value->'answer') = 'object' and not (ans ? e.key) and not (sh ? e.key);
  end if;
  -- the set without "counts toward" (Tim's triangle is his own: nothing of it reaches the vendor)
  return jsonb_build_object('set', (select jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)))
      from (select public.ap_pri_for(s.appraisal_id) as st) z), 'places', public.ap_pri_places(public.ap_pri_for(s.appraisal_id)),
    'answers', ans, 'shared', sh, 'suggestions', sug, 'finished', r.finished_at is not null,
    -- the home whose campaign the closing panel's button opens, once Tim has shared it with this round's sellers (null until then)
    'campaign', (select t.property_id from public.property_timelines t where t.property_id = s.property_id and t.closed_at is null and t.campaign_shared_at is not null and public.timeline_party(s.property_id)));
end $$;

-- ── 3. A changed answer ────────────────────────────────────────────────────────
alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'answer_changed'));

-- 050's, and a note for Tim when it changes an answer he already had (their own, or one they gave together with him)
create or replace function public.vendor_priorities_save(p_snapshot uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); st jsonb; q jsonb; v jsonb; rid uuid; cid uuid; pos int;
  own jsonb; own_at timestamptz; sh jsonb; sh_at timestamptz; prev jsonb; mine boolean; quiet constant text[] := '{confirmed,from_suggestion,with_tim,q,type}';
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  st := public.ap_pri_for(s.appraisal_id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  v := public.ap_pri_answer(q, p_value);
  if v is null then raise exception 'Add an answer first'; end if;
  -- "confirmed" or "changed from a suggestion" only where Tim ticked a suggestion for this question for this person
  if (v ? 'confirmed' or v ? 'from_suggestion') and not exists (select 1 from public.appraisal_priorities r where r.chain_id = s.chain_id and r.email = em
       and r.suggestions->p_key->'shown' = 'true'::jsonb) then
    raise exception 'There''s no suggestion to confirm for this question';
  end if;
  rid := public.ap_pri_row(s, em, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  -- what Tim had before this one (their row is held by ap_pri_row, so two saves at once take turns)
  select a.value, a.answered_at into own, own_at from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = rid and a.question_key = p_key;
  select a.value, a.answered_at into sh, sh_at from public.qa_answers a
    where a.source = 'appraisal_priorities' and a.source_ref = any (public.ap_pri_shared(s.chain_id, em)) and a.question_key = p_key order by a.answered_at desc limit 1;
  mine := own is not null and (sh is null or own_at >= sh_at); prev := case when mine then own else sh end;
  if mine and (own - 'with_tim') = v then return jsonb_build_object('saved', true, 'at', own_at); end if;   -- the same again: nothing to change
  -- a question of Tim's own joins the bank the first time it is answered (its wording then; each answer keeps the wording its person saw)
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as a (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, s.property_id, cid, v, 'appraisal_priorities', rid, true, em)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(a.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  if prev is not null and (prev - quiet) is distinct from (v - quiet)
     -- still writing their first answer: one of their own, less than ten minutes old, that has never been changed
     and not (mine and not (own ? 'with_tim') and own_at > now() - interval '10 minutes'
       and not exists (select 1 from public.appraisal_events e where e.chain_id = s.chain_id and e.actor = em and e.kind = 'answer_changed' and e.detail->>'key' = p_key))
     -- one note for each question until the email has gone
     and not exists (select 1 from public.appraisal_events e where e.snapshot_id = s.id and e.actor = em and e.kind = 'answer_changed' and e.detail->>'key' = p_key and e.notified_at is null and e.seen_at is null) then
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail)
      values (s.id, s.chain_id, s.property_id, 'answer_changed', em, jsonb_build_object('version', s.version, 'key', p_key, 'question', left(q->>'text', 300)));
  end if;
  return jsonb_build_object('saved', true, 'at', now());
end $$;

-- every person and copy with something due an email: document opens (051), and now changed answers. The shape is the same, so the
-- five-minute job (052) and Tim's Home carry both
create or replace function public.appraisal_doc_opens_due() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('snapshot_id', z.snapshot_id, 'actor', z.actor)), '[]'::jsonb) from (
    select q.snapshot_id, q.actor from (
      select o.snapshot_id, o.actor from public.appraisal_doc_opens o
       where not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = o.snapshot_id and m.actor = o.actor and o.id = any(m.open_ids))
       group by o.snapshot_id, o.actor having min(o.at) <= now() - interval '10 minutes' limit 50) q
    union
    select c.snapshot_id, c.actor from (
      select e.snapshot_id, e.actor from public.appraisal_events e where e.kind = 'answer_changed' and e.notified_at is null
       group by e.snapshot_id, e.actor having min(e.at) <= now() - interval '10 minutes' limit 50) c) z
$$;
-- one person's changed answers on one copy, taken once, ten minutes after the first: the questions, never the answers. Null: nothing due
create function public.appraisal_changes_claim(p_snapshot uuid, p_actor text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ids bigint[]; first_at timestamptz; qs jsonb; em text := lower(btrim(coalesce(p_actor, '')));
begin
  perform pg_advisory_xact_lock(hashtextextended('appraisal_changes_mail:' || coalesce(p_snapshot::text, '') || ':' || em, 0));
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null then return null; end if;
  select array_agg(e.id), min(e.at) into ids, first_at from public.appraisal_events e where e.snapshot_id = s.id and e.actor = em and e.kind = 'answer_changed' and e.notified_at is null;
  if ids is null or first_at > now() - interval '10 minutes' then return null; end if;
  update public.appraisal_events set notified_at = now() where id = any (ids);
  select jsonb_agg(z.question order by z.at) into qs from (select e.detail->>'question' as question, min(e.at) as at from public.appraisal_events e where e.id = any (ids) group by 1) z;
  return jsonb_build_object('questions', qs, 'address', s.content->>'address', 'appraisal_id', s.appraisal_id, 'property_id', s.property_id, 'version', s.version,
    'who', (select r->>'name' from jsonb_array_elements(s.recipients) r where lower(r->>'email') = em limit 1), 'email', em);
end $$;

-- ── 4. The timeline's templates, by part ───────────────────────────────────────
alter table public.timeline_templates add column part text constraint timeline_templates_part_check check (part in ('prep', 'photos', 'market', 'settle'));
update public.timeline_templates set part = 'market' where key in ('sale_deadline', 'auction') and kind = 'segment';
update public.timeline_templates set part = 'settle' where key = 'settlement' and kind = 'segment';

insert into public.timeline_templates (key, kind, name, blurb, stages, parts, lengths, steps, method, position, updated_by, part)
select v.key, 'segment', v.name, v.blurb, v.stages::smallint[], '{}', v.lengths::jsonb, v.steps::jsonb, v.method::jsonb,
    (select coalesce(max(position), 0) from public.timeline_templates) + v.n, 'your campaign', v.part
from (values
  (1, 'light_tidy', 'prep', 'Light tidy', 'A tidy up and the garden, then ready', '{4}', '{"4":10}',
   '[{"stage":4,"title":"Tidy, clean and clear the benches","day":0},{"stage":4,"title":"Lawns and gardens tidied","day":4},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (2, 'declutter_style', 'prep', 'Declutter and style', 'Clear out, then style each room for the buyers you have in mind', '{4}', '{"4":21}',
   '[{"stage":4,"title":"Declutter, room by room","day":0},{"stage":4,"title":"Anything you won''t need goes to storage","day":7},{"stage":4,"title":"Rooms styled for the buyers we have in mind","day":-8,"from":"end"},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (3, 'repairs_first', 'prep', 'Repairs first', 'Small repairs and painting before the styling', '{4}', '{"4":35}',
   '[{"stage":4,"title":"List the repairs worth doing, and who will do them","day":0},{"stage":4,"title":"Repairs and painting done","day":-14,"from":"end"},{"stage":4,"title":"Declutter and clean","day":-10,"from":"end"},{"stage":4,"title":"Walk through together before the photos","day":-7,"from":"end"}]', null),
  (4, 'day_shoot', 'photos', 'Day shoot', 'Photos in good daylight', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-5,"from":"end"},{"stage":4,"title":"Photos ready for you to look over","day":-3,"from":"end"}]', null),
  (5, 'twilight', 'photos', 'Twilight', 'Daylight photos, and again at dusk', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-6,"from":"end"},{"stage":4,"title":"Twilight photos, lights on","day":-6,"from":"end"},{"stage":4,"title":"Photos ready for you to look over","day":-3,"from":"end"}]', null),
  (6, 'drone_3d', 'photos', 'Drone and 3D', 'Daylight photos, the home from above and a 3D walk through', '{4}', '{}',
   '[{"stage":4,"title":"Photos in good daylight","day":-6,"from":"end"},{"stage":4,"title":"Drone photos, on a still day","day":-6,"from":"end"},{"stage":4,"title":"3D walk through and floor plan","day":-5,"from":"end"},{"stage":4,"title":"Photos and tour ready for you to look over","day":-3,"from":"end"}]', null),
  (7, 'deadline_4wk', 'market', '4-week deadline', 'A deadline four weeks after going live', '{4,5,6}', '{"5":28}',
   '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"First open home","day":3,"time":"11am"},{"stage":5,"title":"Your weekly report","day":5},{"stage":5,"title":"Second open home","day":10,"time":"11am"},{"stage":5,"title":"Your weekly report","day":12},{"stage":5,"title":"Third open home","day":17,"time":"11am"},{"stage":5,"title":"Your weekly report","day":19},{"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},{"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},{"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]',
   '{"method":"deadline","from":"end","day":0,"time":"16:00"}'),
  (8, 'negotiation', 'market', 'Negotiation', 'Open to offers from the first day, with no finish date', '{4,5,6}', '{"5":42}',
   '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"First open home","day":3,"time":"11am"},{"stage":5,"title":"Your weekly report","day":5},{"stage":5,"title":"Second open home","day":10,"time":"11am"},{"stage":5,"title":"Your weekly report","day":12},{"stage":5,"title":"We look together at how it''s going, and what to change","day":21},{"stage":6,"title":"Each offer brought to you as it comes: you decide"}]',
   '{"method":"negotiation"}'),
  (9, 'section_campaign', 'market', 'Section', 'Bare land, priced, over a longer campaign', '{4,5,6}', '{"5":90}',
   '[{"stage":4,"title":"Boundaries marked and the section mown","day":0},{"stage":4,"title":"Photos and media","day":-5,"from":"end"},{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},{"stage":5,"title":"Goes live online","day":0},{"stage":5,"title":"Builders and developers told","day":2},{"stage":5,"title":"Your weekly report","day":7},{"stage":5,"title":"We look together at how it''s going, and what to change","day":28},{"stage":6,"title":"Each offer brought to you as it comes: you decide"}]',
   '{"method":"priced"}'),
  (10, 'settlement_4wk', 'settle', '4-week settlement', 'A quick settlement, four weeks from unconditional', '{8}', '{"8":28}',
   '[{"stage":8,"title":"About a week out: the buyers'' pre-settlement inspection","day":-7,"from":"end"},{"stage":8,"title":"Settlement day: your sale is complete","day":0,"from":"end"},{"stage":8,"title":"Keys handed to the buyers","day":0,"from":"end"},{"stage":8,"title":"Commission received","day":1,"from":"end","hidden":true}]', null),
  (11, 'settlement_long', 'settle', 'Long settlement', 'Three months from unconditional, for time to find the next home', '{8}', '{"8":90}',
   '[{"stage":8,"title":"Halfway: check in on your next home and the movers","day":-45,"from":"end"},{"stage":8,"title":"About a week out: the buyers'' pre-settlement inspection","day":-7,"from":"end"},{"stage":8,"title":"Settlement day: your sale is complete","day":0,"from":"end"},{"stage":8,"title":"Keys handed to the buyers","day":0,"from":"end"},{"stage":8,"title":"Commission received","day":1,"from":"end","hidden":true}]', null)
  ) v(n, key, part, name, blurb, stages, lengths, steps, method)
on conflict (key) do nothing;

-- Settings: which part of Your campaign a segment on his list belongs to (none: it stays on the timeline's own list only)
create function public.agent_timeline_template_part(p_key text, p_part text) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_part is not null and p_part not in ('prep', 'photos', 'market', 'settle') then raise exception 'Choose Preparation, Photos and media, On the market or Offers and settlement'; end if;
  update public.timeline_templates set part = p_part, updated_at = now(), updated_by = public.timeline_me() where key = p_key and kind = 'segment';
  if not found then raise exception 'That template isn''t on your list'; end if;
end $$;

-- ── 5. Your campaign, kept with the round of owners ────────────────────────────
alter table public.property_timelines add column campaign_package jsonb constraint property_timelines_campaign_package_check check (campaign_package is null or (jsonb_typeof(campaign_package) = 'object' and length(campaign_package::text) <= 8000)),
  add column campaign_shared_at timestamptz, add column campaign_shared_by text;

-- 075's, without the three new columns: choosing a package or sharing is not a change to the dates or steps
create or replace function public.timeline_state(p_timeline uuid) returns jsonb language sql stable security definer set search_path = public set timezone = 'UTC' as $$
  select jsonb_build_object('timeline', to_jsonb(t) - '{removed_batch,updated_at,campaign_package,campaign_shared_at,campaign_shared_by}'::text[],
    'stages', (select jsonb_agg(to_jsonb(s) - 'updated_at' order by s.stage) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - 'updated_at' order by x.id), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id))
  from public.property_timelines t where t.id = p_timeline $$;

-- one picker: the part's template swapped for another (null: none), by 073's own segment rules, so his own, changed and ticked steps stay
-- and no date moves. The photos plan names the shoot itself, so the campaign's plain "Photos and media" step makes way for it (kept as the
-- timeline's last batch, so it can be put back). All or nothing
create function public.agent_campaign_part(p_timeline uuid, p_part text, p_key text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; k text; n int := 0; ids uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_part is null or p_part not in ('prep', 'photos', 'market', 'settle') then raise exception 'Choose Preparation, Photos and media, On the market or Offers and settlement'; end if;
  t := public.timeline_take(p_timeline);
  if p_key is not null and not exists (select 1 from public.timeline_templates g where g.key = p_key and g.part = p_part and g.kind = 'segment' and g.archived_at is null) then raise exception 'That template isn''t on your list for this part'; end if;
  foreach k in array t.segments loop
    if k is distinct from p_key and exists (select 1 from public.timeline_templates g where g.key = k and g.part = p_part) then perform public.timeline_segment_off(t.id, k); end if;
  end loop;
  select * into t from public.property_timelines where id = t.id;
  if p_key is not null then n := public.timeline_segment_put(t, p_key, public.timeline_me()); end if;
  if exists (select 1 from public.property_timelines x, unnest(x.segments) u join public.timeline_templates g on g.key = u and g.part = 'photos' where x.id = t.id) then
    select array_agg(s.id) into ids from public.timeline_steps s join public.timeline_templates g on g.key = s.segment and g.part = 'market'
      where s.timeline_id = t.id and s.title = 'Photos and media' and s.done_at is null and not s.edited;
    if ids is not null then perform public.timeline_steps_off(t.id, ids, 'photos'); end if;
  end if;
  return jsonb_build_object('ok', true, 'steps', n, 'photos', coalesce(cardinality(ids), 0));
end $$;

-- the marketing package chosen before an agreement: rebuilt from the keys the builder uses, no more
create function public.agent_campaign_package(p_timeline uuid, p_package jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; o jsonb; x record; e jsonb; items jsonb := '{}'::jsonb; ex jsonb := '[]'::jsonb; qu jsonb := '{}'::jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_package is not null and jsonb_typeof(p_package) <> 'null' then
    if jsonb_typeof(p_package) <> 'object' or jsonb_typeof(coalesce(p_package->'items', '{}'::jsonb)) <> 'object' or jsonb_typeof(coalesce(p_package->'extras', '[]'::jsonb)) <> 'array' or jsonb_typeof(coalesce(p_package->'quoted', '{}'::jsonb)) <> 'object' then raise exception 'That package doesn''t look right'; end if;
    for x in select key, value from jsonb_each(coalesce(p_package->'items', '{}'::jsonb)) loop
      if x.key !~ '^[a-z0-9_]{1,30}$' or jsonb_typeof(x.value) <> 'number' or (x.value #>> '{}') !~ '^[1-9][0-9]?$' then raise exception 'That package doesn''t look right'; end if;
      items := items || jsonb_build_object(x.key, x.value);
    end loop;
    for x in select key, value from jsonb_each(coalesce(p_package->'quoted', '{}'::jsonb)) loop
      if x.key !~ '^[a-z0-9_]{1,30}$' or jsonb_typeof(x.value) <> 'string' or length(x.value #>> '{}') > 20 then raise exception 'A quoted price is short, like $450'; end if;
      qu := qu || jsonb_build_object(x.key, x.value);
    end loop;
    for e in select value from jsonb_array_elements(coalesce(p_package->'extras', '[]'::jsonb)) loop
      if jsonb_typeof(e) <> 'object' or length(coalesce(e->>'name', '')) > 120 or length(coalesce(e->>'price', '')) > 20 then raise exception 'Keep each extra item to 120 letters and a short price'; end if;
      ex := ex || jsonb_build_object('name', btrim(coalesce(e->>'name', '')), 'price', btrim(coalesce(e->>'price', '')));
    end loop;
    if jsonb_array_length(ex) > 20 then raise exception 'Up to 20 extra items'; end if;
    o := jsonb_build_object('pkg', case when p_package->>'pkg' ~ '^[a-z0-9_]{1,30}$' then p_package->>'pkg' end, 'band', case when p_package->>'band' ~ '^[a-z0-9_]{1,30}$' then p_package->>'band' end,
      'items', items, 'extras', ex, 'quoted', qu, 'override', left(btrim(coalesce(p_package->>'override', '')), 20));
    if items = '{}'::jsonb and ex = '[]'::jsonb then o := null; end if;
  end if;
  update public.property_timelines set campaign_package = o where id = t.id;
  return jsonb_build_object('ok', true, 'package', o);
end $$;

-- the calendar link's key while a campaign is shared: nobody reads this table but the functions below
create table public.campaign_calendars (
  timeline_id uuid primary key references public.property_timelines(id) on delete cascade,
  key text not null unique check (key ~ '^[A-Za-z0-9_-]{43}$'),
  made_at timestamptz not null default now()
);
alter table public.campaign_calendars enable row level security;
revoke all on table public.campaign_calendars from public, anon, authenticated, service_role;

-- "Share the campaign with them": this round of owners only, on or off again. The calendar link comes and goes with it
create function public.agent_campaign_share(p_timeline uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if coalesce(p_on, false) is distinct from (t.campaign_shared_at is not null) then
    update public.property_timelines set campaign_shared_at = case when p_on then now() end, campaign_shared_by = case when p_on then public.timeline_me() end where id = t.id returning * into t;
    insert into public.property_events (property_id, actor, kind, detail) values (t.property_id, public.timeline_me(), case when p_on then 'campaign_shared' else 'campaign_unshared' end, jsonb_build_object('timeline', t.id, 'cycle', t.cycle));
    delete from public.campaign_calendars where timeline_id = t.id;
    if p_on then insert into public.campaign_calendars (timeline_id, key) values (t.id, public.offer_token()); end if;
  end if;
  return jsonb_build_object('ok', true, 'shared_at', t.campaign_shared_at);
end $$;

-- "Make a new link": the old one stops at once, and each seller adds the new one
create function public.agent_campaign_calendar_new(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; k text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.campaign_calendars set key = public.offer_token(), made_at = now() where timeline_id = t.id and t.campaign_shared_at is not null returning key into k;
  if k is null then raise exception 'Share the campaign with them first'; end if;
  insert into public.property_events (property_id, actor, kind, detail) values (t.property_id, public.timeline_me(), 'campaign_calendar_new', jsonb_build_object('timeline', t.id, 'cycle', t.cycle));
  return jsonb_build_object('ok', true, 'calendar', k);
end $$;
-- a calendar app's own door, through the campaign-calendar function only: the key turned into exactly what vendor_timeline_read gives this
-- round's sellers, by the same internal function. Not a key, an old one, one switched off, or an earlier round's: null, all the same
create function public.campaign_calendar_read(p_key text) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) from public.campaign_calendars k join public.property_timelines t on t.id = k.timeline_id
   where k.key = p_key and t.closed_at is null and t.campaign_shared_at is not null $$;

-- what a seller may see of the campaign: the timeline's own answer (timeline_seller_view: nothing hidden, no note, no comment), the photo
-- shot list from the buyers chosen, and what is in the package, by item, never a price; and the calendar link's key while it is shared. One
-- answer, two doors. Internal
create function public.campaign_seller_view(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) || jsonb_build_object('shared', t.campaign_shared_at is not null,
    'calendar', (select k.key from public.campaign_calendars k where k.timeline_id = t.id and t.campaign_shared_at is not null),
    'shots', coalesce((select b.shots from public.buyer_plans b where b.property_id = t.property_id), '[]'::jsonb),
    'package', case when t.campaign_package is not null then jsonb_build_object('pkg', t.campaign_package->'pkg', 'band', t.campaign_package->'band', 'items', t.campaign_package->'items',
      'extras', (select coalesce(jsonb_agg(jsonb_build_object('name', e.v->'name') order by e.i), '[]'::jsonb) from jsonb_array_elements(coalesce(t.campaign_package->'extras', '[]'::jsonb)) with ordinality e(v, i) where e.v->>'name' <> '')) end) $$;
-- the same answer for Tim, to go through with them in the room (null: no timeline)
create function public.agent_campaign_show(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then return null; end if;
  return public.campaign_seller_view(t);
end $$;
-- a seller's own: this round's sellers only (073's timeline_party), and only once Tim has shared it
create function public.vendor_campaign_read(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if auth.uid() is null or p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null and campaign_shared_at is not null;
  if not found then raise exception 'Not found'; end if;
  return public.campaign_seller_view(t);
end $$;
create or replace function public.vendor_timelines_mine() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address, 'campaign', t.campaign_shared_at is not null) order by p.address), '[]'::jsonb)
  from public.properties p join public.property_timelines t on t.property_id = p.id and t.closed_at is null
  where auth.uid() is not null and public.timeline_party(p.id) $$;

-- ── 6. Who may call what ───────────────────────────────────────────────────────
revoke all on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_package(uuid, jsonb), public.agent_campaign_share(uuid, boolean), public.agent_campaign_calendar_new(uuid),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) from public, anon;
grant execute on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_package(uuid, jsonb), public.agent_campaign_share(uuid, boolean), public.agent_campaign_calendar_new(uuid),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) to authenticated;
revoke all on function public.campaign_seller_view(public.property_timelines), public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) from public, anon, authenticated;
grant execute on function public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) to service_role;
