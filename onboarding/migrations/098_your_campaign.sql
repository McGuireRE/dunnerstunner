-- 098 (provisional number, not applied): "Your campaign" (CAMPAIGN-PAGE-PLAN.md, job 2c). Look 14. Goes on after 092, 095, 096 and 097.
--
-- One new table, and only for the calendar link (section 5 of the plan). Everything else is kept where the portal already keeps it:
--   qa_answers.value.comment        a short comment beside an answer to a Your priorities question (up to 500 letters). ap_pri_answer
--                               keeps it, so it is saved by the same functions as the answer (the seller's own, and Tim's in person).
--   property_timelines              six columns, one set for each round of owners: campaign_package (the marketing package chosen
--                               before an agreement: the same shape as the agreement's own campaign, prices never copied from the
--                               price list), campaign_shared_at and campaign_shared_by ("Share the campaign with them"),
--                               campaign_buyers_ok_at (Tim said a buyer plan started with earlier owners is right for these ones),
--                               campaign_undo (the timeline as it was before the last pick on Your campaign, so Undo is exact. The
--                               timeline's own removed_batch, "Put them back" and "Offer fell over", is never touched from here), and
--                               campaign_owner_new (for a person's row on the file: when its name and its email were each given to
--                               someone else, when a helper was made an owner, and when a join of two doubled homes brought them here,
--                               which counts as both. Times only, never a name or an email).
--   qa_answers.first_at             when an answer was first given, so "still writing it" is counted from the first save and not the
--                               last. Empty on answers from before this: those are never still being written.
--   timeline_steps.time_round       which time round of its stage a template's step went in for, and timeline_stages.time_round, which one the
--                               stage is on now (empty: the first), with timeline_stages.ran_to and both tables' round_was beside
--                               it. See section 5. Not the round of owners (property_timelines.cycle), which has a timeline of its own.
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
--                               when sharing stops, so a link once switched off never works again. It is never in an event or an error
--                               of ours; Supabase's own request logs may hold the address a calendar app asked for, key and all.
--                               An owner taken off the file (trigger campaign_person_off on property_people) changes the key at once,
--                               and Tim is told to give the others the new link.
--
-- Replaced, each checked against the live function's fingerprint first, so a function that has moved on since stops the migration:
--   ap_pri_answer (050)             keeps the comment; a comment on its own is an answer too.
--   vendor_priorities_read (050)    also gives "shared" (what they answered together with Tim, where that is newer than their own),
--                               "places" (where each question's box sits) and "campaign" (the home, once its campaign is shared).
--   vendor_priorities_save (050)    notes a changed answer. A first answer, or finishing it off within ten minutes of first giving it, is
--                               not a change.
--   appraisal_event_mine (037)      a changed answer is not a vendor's own event to report either: the ten-minute email carries it.
--   appraisal_doc_opens_due (051)   also names the people whose changed answers are due an email (same shape, so 052's job is untouched).
--   appraisal_snapshot_build (091)  seals look 14, and the closing panel's earlier standard button as the new one.
--   timeline_state (075)            leaves the six new columns of property_timelines out, so sharing or a package never spoils an Undo, and
--                               names a step's or a stage's time round only where it has one, so what an "Offer fell over" kept before this
--                               still matches.
--   timeline_json (075)             leaves campaign_undo and campaign_owner_new out of what Tim's screens read, as it does removed_batch, and
--                               the time rounds, which are only for the templates.
--   timeline_segment_put (075)      a template put on again gives this time round all its steps, once each (section 5): one that is there
--                               already is not doubled, nothing hidden comes back, and nothing from an earlier time round stands in
--                               for a new one. The timeline's Templates sheet uses it too and had the same fault.
--   vendor_timelines_mine (073)     says whether the campaign is shared.
--   agent_timelines_brief (073)     says when a calendar link changed because someone was taken off the file, for Tim's Home (Needs you).
--   property_goes_with (096)        names a marketing package among what goes with a removed file.
--   double_side, double_plan (097)  name a marketing package among what is on a doubled home, and what stays behind when two are joined.
--
-- Nothing signed or sealed changes: no agreement, signature, fingerprint or standing trigger, and no sent appraisal. Fees and prices: the
-- seller's answer (campaign_seller_view) names what is in the package and never a price, a price band, or an extra whose name reads like one.

set local lock_timeout = '5s';

do $$ declare r record; begin
  for r in select * from (values
      ('ap_pri_answer', 'd77108c9162e4a41ad4c054403804405'), ('vendor_priorities_read', 'db16824ad70e1cfe15d4eb8d77e91513'),
      ('vendor_priorities_save', '85489d214f034c283c3af68995abc715'), ('appraisal_doc_opens_due', '49cc44f078962ddb6e103c003193f8f5'),
      ('appraisal_snapshot_build', '566f250dd45488fbfbb34c81e824d853'), ('timeline_state', 'd6b7e7f80c16469ded7cd24f2051c308'),
      ('vendor_timelines_mine', '42921ff229b3a422f09ad5c99fa2bc17'), ('appraisal_event_mine', 'a48ba832eb6ea3c7731dbb4cc39ce033'),
      ('timeline_json', 'afb28db423391e5ea15fed232ab68042'), ('timeline_segment_put', '036a0e8fd90945366b7292f891d6d8cc'),
      ('agent_timelines_brief', '2d953c4ea4ef07fbbe603beccd1405ef'), ('property_goes_with', 'a6685643fd6b529e3dfb3c8811c4970a'),
      ('double_side', 'c1e38a23dc908ec8c4ad533cebb656f2'), ('double_plan', '25e0d72eac50a9ddf2cd0c59d021fb53')) v(fn, want) loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regproc)) is distinct from r.want then raise exception '% has changed since this was written, so nothing was applied', r.fn; end if;
  end loop;
end $$;

-- ── 1. The closing panel's standard button ─────────────────────────────────────
create function public.ap_closer_button_old() returns text language sql immutable set search_path = public as $$ select 'You''re my preferred agent, let''s talk'::text $$;
create function public.ap_closer_button_new() returns text language sql immutable set search_path = public as $$ select 'Let''s plan your campaign'::text $$;
revoke all on function public.ap_closer_button_old(), public.ap_closer_button_new() from public, anon, authenticated;

-- templates, and appraisals not yet sent, still holding the earlier standard button word for word take the new one (053's way with the
-- blurb); anything Tim wrote himself is left alone. When Tim last changed each one stays as it was: a trigger of this migration's own,
-- made here and gone again below, puts updated_at back after the standing one has moved it (they run in order of name). None is switched off
create function public.zz_campaign_keep_updated() returns trigger language plpgsql set search_path = public as $$ begin new.updated_at := old.updated_at; return new; end $$;
create trigger zz_campaign_keep_updated before update on public.appraisal_templates for each row execute function public.zz_campaign_keep_updated();
create trigger zz_campaign_keep_updated before update on public.appraisal_views for each row execute function public.zz_campaign_keep_updated();
update public.appraisal_templates set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views set setup = jsonb_set(setup, '{closer,button}', to_jsonb(public.ap_closer_button_new()))
 where status is distinct from 'sent' and jsonb_typeof(setup->'closer') = 'object' and btrim(regexp_replace(coalesce(setup->'closer'->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old();
update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new())) else s end order by i) from jsonb_array_elements(v.sections) with ordinality as e(s, i))
 where v.status is distinct from 'sent' and jsonb_typeof(v.sections) = 'array'
   and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'button', ''), '\s+', ' ', 'g')) = public.ap_closer_button_old());
drop trigger zz_campaign_keep_updated on public.appraisal_templates;
drop trigger zz_campaign_keep_updated on public.appraisal_views;
drop function public.zz_campaign_keep_updated();

-- 091's text, with the new look and the button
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
  -- 098: the closing panel's button (Tim, 24 December 2026): one still holding the earlier standard words word for word takes the new ones;
  -- Tim's own words are kept. A copy sealed before (look 13 or below) is never touched, and keeps its button and what it opens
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
    if not c.ad_hidden and btrim(c.ad_text) <> '' then   -- 091: a hidden advert is never sealed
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 14, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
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
  c := case when jsonb_typeof(v->'comment') = 'string' then btrim(v->>'comment') else '' end;   -- 098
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
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done',
  'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed'));

-- when each answer was first given (the default is set after, so answers already there stay empty rather than read as new)
alter table public.qa_answers add column first_at timestamptz;
alter table public.qa_answers alter column first_at set default now();

-- 037's, and not a changed answer: the ten-minute job tells Tim of those, all together
create or replace function public.appraisal_event_mine(p_event bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.appraisal_events e where e.id = p_event and e.kind not in ('sent', 'answer_changed') and e.notified_at is null
    and e.actor = lower(coalesce(auth.jwt()->>'email', '')))
$$;

-- 050's, and a note for Tim when it changes an answer he already had (their own, or one they gave together with him)
create or replace function public.vendor_priorities_save(p_snapshot uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); st jsonb; q jsonb; v jsonb; rid uuid; cid uuid; pos int;
  own jsonb; own_at timestamptz; own_first timestamptz; sh jsonb; sh_at timestamptz; prev jsonb; mine boolean; quiet constant text[] := '{confirmed,from_suggestion,with_tim,q,type}';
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
  select a.value, a.answered_at, a.first_at into own, own_at, own_first from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = rid and a.question_key = p_key;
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
     -- still writing their first answer: one of their own, first given less than ten minutes ago, that has never been changed
     and not (mine and not (own ? 'with_tim') and coalesce(own_first > now() - interval '10 minutes', false)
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
  add column campaign_shared_at timestamptz, add column campaign_shared_by text, add column campaign_buyers_ok_at timestamptz, add column campaign_undo jsonb,
  add column campaign_owner_new jsonb not null default '{}'::jsonb constraint property_timelines_campaign_owner_new_check check (jsonb_typeof(campaign_owner_new) = 'object');

-- people a join of two doubled homes (097) brought to a home before this went on: noted as campaign_person_off notes them from now on, from what
-- the join kept on the home that went
update public.property_timelines t set campaign_owner_new = m.o from (
  select pp.property_id, jsonb_object_agg(pp.id::text, jsonb_build_object('owner', r.kept->'joined'->'at', 'came', r.kept->'joined'->'at')) o
    from public.record_shelf r cross join lateral jsonb_array_elements_text(r.kept->'joined'->'moved'->'property_people.property_id') i(id)
    join public.property_people pp on pp.id = i.id::uuid and pp.property_id = (r.kept->'joined'->>'to')::uuid
   where r.kind = 'property' and r.kept ? 'joined' group by pp.property_id) m
 where t.property_id = m.property_id and t.closed_at is null;

-- Which time round a step belongs to. A home that comes back to the market goes through the same stages on the same timeline, so each stage
-- carries a number that goes up when it starts again, and a template's step is stamped with its stage's number as it goes in. That is the
-- whole rule: a step is here already when it carries the number its stage is on now. No date is compared, so a stage that runs late, or a step
-- moved or ticked on another day, changes nothing. Empty is the first time round: every step and stage from before this.
-- What starts again goes together: Capture and Warm; Appraise; Preparation, On the market and Negotiate (one campaign); Conditions and Settle
-- (one offer). When it goes up:
--   the home moves back over a stage it had really been in before today (timeline_round_moved): below On the market, the campaign; from
--     Preparation, Preparation; from Conditions or Settle, the offer, and always when an offer fell over. A stage tapped and put back the
--     same day is not a time round. The other way about is: a campaign that has run, moved back to Preparation by mistake and forward again,
--     even the same day, counts as a new one, for that is what relisting looks like. And a campaign that goes on after an offer (back to
--     On the market or Negotiate) is the same one;
--   or it is left where it was, and a template goes on (timeline_round_open) with the campaign's end gone by, or with its new start after the
--     day it had been running to. ran_to keeps that day, from the first change of the dates (timeline_round_dates); 'infinity' says the next
--     campaign has its steps already and is waiting for its new dates. So "the same campaign, longer" is the end moved out first, and only
--     then a template: chosen while the end has gone by, it is the next campaign's.
-- What was still to do when a stage starts again, and hasn't been changed by hand, goes with it into the new time round (not of an offer that
-- fell over). round_was is only for the page's Undo: what the number (or ran_to) was before the dates last moved, so dates put back put it back
alter table public.timeline_stages add column time_round smallint constraint timeline_stages_time_round_check check (time_round >= 1), add column ran_to date,
  add column round_was jsonb constraint timeline_stages_round_was_check check (jsonb_typeof(round_was) = 'array');
alter table public.timeline_steps add column time_round smallint constraint timeline_steps_time_round_check check (time_round >= 1),
  add column round_was jsonb constraint timeline_steps_round_was_check check (jsonb_typeof(round_was) = 'array');

-- 075's, without the six new columns: choosing a package or sharing is not a change to the dates or steps. A time round is, once there is one
create or replace function public.timeline_state(p_timeline uuid) returns jsonb language sql stable security definer set search_path = public set timezone = 'UTC' as $$
  select jsonb_build_object('timeline', to_jsonb(t) - '{removed_batch,updated_at,campaign_package,campaign_shared_at,campaign_shared_by,campaign_buyers_ok_at,campaign_undo,campaign_owner_new}'::text[],
    'stages', (select jsonb_agg(to_jsonb(s) - array['updated_at', case when s.time_round is null then 'time_round' else '' end, case when s.ran_to is null then 'ran_to' else '' end, case when s.round_was is null then 'round_was' else '' end] order by s.stage) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - array['updated_at', case when x.time_round is null then 'time_round' else '' end, case when x.round_was is null then 'round_was' else '' end] order by x.id), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id))
  from public.property_timelines t where t.id = p_timeline $$;

-- 075's, with the last pick's Undo left out too (it is only for agent_campaign_part_undo), when an owner's row was given to someone else, and
-- the time rounds
create or replace function public.timeline_json(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'timeline', to_jsonb(t) - '{removed_batch,campaign_undo,campaign_owner_new}'::text[],
    'address', p.address, 'profile_only', p.profile_only, 'property_stage', p.stage, 'today', timeline_today(),
    'stages', (select coalesce(jsonb_agg(to_jsonb(s) - '{time_round,ran_to,round_was}'::text[] order by s.stage), '[]'::jsonb) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - '{time_round,round_was}'::text[] order by x.stage, x.on_date nulls last, x.position, x.created_at), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id),
    'comments', (select coalesce(jsonb_agg(to_jsonb(c) order by c.at desc), '[]'::jsonb) from public.timeline_comments c where c.timeline_id = t.id),
    'suggestion', public.timeline_suggestion(t),
    'cycles', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'cycle', o.cycle, 'stage', o.stage, 'closed_at', o.closed_at, 'created_at', o.created_at) order by o.cycle), '[]'::jsonb)
      from public.property_timelines o where o.property_id = t.property_id),
    'schedule', (select jsonb_build_object('agreement_id', a.id, 'ref', a.ref, 'countersigned_at', a.countersigned_at, 'method', a.config->>'method',
        'phases', timeline_len(a.config->'schedule'->'phases'), 'events', coalesce(timeline_len(a.config->'schedule'->'events'), 0))
      from public.agreements a where a.property_id = t.property_id and a.status = 'countersigned' and timeline_in_cycle(t.property_id, a.created_at)
        and timeline_len(a.config->'schedule'->'phases') >= 3
      order by a.countersigned_at desc limit 1),
    'removed', case when coalesce(timeline_len(t.removed_batch->'steps'), 0) > 0 then jsonb_build_object('at', t.removed_batch->'at', 'why', t.removed_batch->'why', 'steps', timeline_len(t.removed_batch->'steps')) end,
    -- "It didn't fall over": what it would put back, and clean while nothing on the timeline has changed since
    'fell', case when t.removed_batch ? 'fell' then jsonb_build_object('at', t.removed_batch->'fell'->'at', 'from', t.removed_batch->'fell'->'from', 'to', t.removed_batch->'fell'->'to',
      'file', t.removed_batch->'fell'->'file', 'clean', timeline_fell_clean(t)) end,
    'accepted', (select jsonb_build_object('agreement_date', g.agreement_date, 'accepted_at', g.accepted_at, 'settlement', g.terms->'settlement')
      from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
        and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz) order by g.accepted_at desc limit 1))
  from public.properties p where p.id = t.property_id $$;

-- has the campaign on this timeline run, this time round: the home is at On the market or later, or one of its steps there is ticked (a home
-- whose stage was never moved on). Internal
create function public.timeline_on_market(p_timeline uuid, p_stage int) returns boolean language sql stable security definer set search_path = public as $$
  select p_stage >= 5 or exists (select 1 from public.timeline_steps x join public.timeline_stages s on s.timeline_id = x.timeline_id and s.stage = 5
    where x.timeline_id = p_timeline and x.stage = 5 and x.segment is not null and x.done_at is not null and coalesce(x.time_round, 1) = coalesce(s.time_round, 1)) $$;

-- the home moved back: every stage it goes back over that it had really been in starts again
create function public.timeline_round_moved() returns trigger language plpgsql security definer set search_path = public as $$
declare td date := public.timeline_today(); been smallint[]; s public.timeline_stages; ran boolean; up smallint[] := '{}'; here boolean := public.timeline_nzday(old.stage_at) < td;
begin
  select coalesce(array_agg(x.stage), '{}') into been from public.timeline_stages x where x.timeline_id = new.id and x.stage > new.stage and x.stage <= old.stage and (x.starts_on < td or (x.stage = old.stage and here));
  select * into s from public.timeline_stages where timeline_id = new.id and stage = 5;
  -- the campaign has run unless it only started today, is still to start, or is the next one, waiting for its dates with nothing ticked in it
  -- On the market yet (0: only a ticked step counts)
  ran := public.timeline_on_market(new.id, case when s.ran_to = 'infinity' then 0 else old.stage end)
    and case when s.starts_on is null then here else s.starts_on < td or coalesce(s.starts_on > s.ran_to, false) end;
  if new.stage <= 4 and ran and (new.stage < 4 or old.stage > 4) then up := '{4,5,6}'; elsif new.stage < 4 and 4 = any (been) then up := '{4}'; end if;
  if new.stage < 3 and (up <> '{}' or been <> '{}') then up := up || '{1,2}'::smallint[]; end if;
  if new.stage <= 3 and old.stage >= 3 and (up <> '{}' or been <> '{}') then up := up || 3::smallint; end if;
  if new.stage < 7 and old.stage > 6 and (been && '{7,8}'::smallint[] or coalesce(new.offer_fell_at = now(), false)) then up := up || '{7,8}'::smallint[]; end if;
  if 9 = any (been) then up := up || 9::smallint; end if;
  update public.timeline_stages x set time_round = case when x.stage = any (up) then coalesce(x.time_round, 1) + 1 else x.time_round end, ran_to = null, round_was = null
    where x.timeline_id = new.id and (x.stage = any (up) or x.ran_to is not null or x.round_was is not null);
  -- what was still to do and never changed by hand goes with it (not where an offer fell over: what he kept of it was that offer's)
  update public.timeline_steps x set time_round = y.time_round, round_was = null from public.timeline_stages y
    where x.timeline_id = new.id and x.stage = any (up) and (x.stage not in (7, 8) or new.offer_fell_at is distinct from now()) and x.segment is not null and x.done_at is null and not x.edited and y.timeline_id = new.id and y.stage = x.stage;
  return null;
end $$;
create trigger timeline_round_moved after update of stage on public.property_timelines for each row when (new.stage < old.stage) execute function public.timeline_round_moved();

-- the dates of the stage the home is at changed: keep the last day it was running to, the earliest of what it was and what it is now (with no
-- end, it has reached today). One that only started today has not run, so its real start put later is not a new time round. Capture, Warm and
-- Appraise have no end to go by: yesterday, so one started again from today is a new time round.
-- Put back to the dates it had before (Undo), it is as it was
create function public.timeline_round_dates() returns trigger language plpgsql security definer set search_path = public as $$
declare td date := public.timeline_today(); h int; was jsonb := coalesce(old.round_was, '[]'::jsonb); this jsonb := jsonb_build_array(old.starts_on, old.ends_on, old.ran_to);
begin
  if was <> '[]'::jsonb and (was->-1) - 2 = jsonb_build_array(new.starts_on, new.ends_on) then
    new.ran_to := (was->-1->>2)::date; new.round_was := nullif(was - (-1), '[]'::jsonb); return new;
  end if;
  if jsonb_array_length(was) >= 40 then was := was - 0; end if;
  if old.ran_to = 'infinity' then   -- the dates it was waiting for
    if new.ends_on is null or new.ends_on >= td then new.ran_to := null; new.round_was := was || jsonb_build_array(this); end if;
    return new;
  end if;
  select stage into h from public.property_timelines where id = new.timeline_id;
  if (old.starts_on < td or old.ran_to is not null) and (h = new.stage or new.stage = 5 and public.timeline_on_market(new.timeline_id, h)) then
    new.ran_to := least(old.ran_to, coalesce(old.ends_on, td), new.ends_on, case when new.stage < 5 then td - 1 end); new.round_was := was || jsonb_build_array(this);
  end if;
  return new;
end $$;
create trigger timeline_round_dates before update on public.timeline_stages for each row
  when (new.stage in (1, 2, 3, 5) and (new.starts_on is distinct from old.starts_on or new.ends_on is distinct from old.ends_on)) execute function public.timeline_round_dates();

-- a step still to do that is given a new day (by hand, or with its bar) belongs to the time round its stage is on now; given back the day it
-- had before that (Undo), it is as it was
create function public.timeline_round_day() returns trigger language plpgsql security definer set search_path = public as $$
declare r smallint;
begin
  if old.round_was is not null and new.on_date is not distinct from (old.round_was->>0)::date then
    new.time_round := (old.round_was->>1)::smallint; new.round_was := null; return new;
  end if;
  select s.time_round into r from public.timeline_stages s where s.timeline_id = new.timeline_id and s.stage = new.stage;
  if new.on_date is not null and r > coalesce(old.time_round, 1) then new.time_round := r; new.round_was := jsonb_build_array(old.on_date, old.time_round); end if;
  return new;
end $$;
create trigger timeline_round_day before update on public.timeline_steps for each row
  when (new.segment is not null and new.done_at is null and new.on_date is distinct from old.on_date) execute function public.timeline_round_day();

-- a template goes on and the home was left where it was: is it for the next time round? The campaign's end has gone by with the home still On
-- the market (and something of it was ticked or changed); or the stage's new start is after the day it had been running to. What is still to do
-- goes with it: a step changed by hand only if it is dated after that day. Internal
create function public.timeline_round_open(t public.property_timelines, g public.timeline_templates) returns void language plpgsql security definer set search_path = public as $$
declare k int; grp smallint[]; s public.timeline_stages; past boolean; ran date;
begin
  foreach k in array case when t.stage <= 3 then array[t.stage::int, 5] else array[5] end loop
    grp := case when k = 5 then '{4,5,6}' when k = 3 then '{3}' else '{1,2}' end;
    continue when not exists (select 1 from jsonb_array_elements(g.steps) e where e->>'stage' = any (grp::text[]));
    select * into s from public.timeline_stages where timeline_id = t.id and stage = k;
    past := t.stage = 5 and k = 5 and s.ends_on < public.timeline_today() and s.ran_to is distinct from 'infinity' and not coalesce(s.starts_on > s.ran_to, false)
      and exists (select 1 from public.timeline_steps x join public.timeline_stages y on y.timeline_id = x.timeline_id and y.stage = x.stage
        where x.timeline_id = t.id and x.stage = any (grp) and x.segment is not null and (x.done_at is not null or x.edited) and coalesce(x.time_round, 1) = coalesce(y.time_round, 1));
    if s.starts_on > s.ran_to then ran := s.ran_to; elsif past then ran := s.ends_on; else continue; end if;
    update public.timeline_stages x set time_round = coalesce(x.time_round, 1) + 1, ran_to = case when x.stage = 5 and past then 'infinity'::date end, round_was = null where x.timeline_id = t.id and x.stage = any (grp);
    update public.timeline_steps x set time_round = y.time_round, round_was = null from public.timeline_stages y
      where x.timeline_id = t.id and x.stage = any (grp) and x.segment is not null and x.done_at is null and (not x.edited or x.on_date > ran) and y.timeline_id = t.id and y.stage = x.stage;
  end loop;
end $$;

-- homes that moved back before this was here, from the history: the stages they went back over are on their second time round, and what a
-- template put in since, was ticked since, or is still to do, belongs to it. An offer that ended before the last one that fell over has that one's
-- mark already (offer_fell_at), so Conditions and Settle stay as they are there. A home whose offer fell over and can still be put back is left as
-- it is, so "It didn't fall over" still can be used
with b as (
  select t.id, s.stage, max(e.at) as at from public.property_timelines t
    join public.property_events e on e.property_id = t.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = t.id::text and e.detail->>'direction' = 'back'
    cross join lateral (select (e.detail->>'from')::int as f, (e.detail->>'to')::int as d) v
    join public.timeline_stages s on s.timeline_id = t.id and (v.d <= 4 and s.stage between case when v.d = 2 then 1 else v.d end and case when v.f >= 5 then 6 else v.f end
      or v.d <= 6 and v.f >= 7 and s.stage in (7, 8) and (t.offer_fell_at is null or e.at > t.offer_fell_at))
  where t.closed_at is null and not coalesce(t.removed_batch ? 'fell', false)
    and not exists (select 1 from public.property_events o where o.property_id = t.property_id and o.kind = 'timeline_stage' and o.detail->>'timeline' = t.id::text
      and (o.detail->>'to')::int = v.f and o.at <= e.at and timeline_nzday(o.at) = timeline_nzday(e.at))
  group by t.id, s.stage
), up as (update public.timeline_stages s set time_round = 2 from b where s.timeline_id = b.id and s.stage = b.stage)
update public.timeline_steps x set time_round = 2 from b where x.timeline_id = b.id and x.stage = b.stage and x.segment is not null and (x.created_at > b.at or x.done_at > b.at or x.done_at is null and not x.edited);

-- a template's steps put in place (075's own dates and rules), each once. One is here already when a step carries the time round its stage is
-- on now and is the same one: the same stage, words and day in the template; or, where the template or the step has been changed since, the same place in
-- it with the same words or the same day. Another template that has come off (a swap part way through) counts where the stage, words and day
-- are the same, for what it left behind is ticked, changed or hidden. A step he hid himself is never put in again, whichever time round. Of a
-- home whose offer fell over before there were time rounds, the Conditions and Settle steps from before it don't count.
-- p_title: only that step. p_again: only in stages started again, by what an earlier time round of it, or of a
-- template that has come off, left there. Gives how many went in. Internal
create function public.timeline_segment_steps(t public.property_timelines, g public.timeline_templates, p_by text, p_title text default null, p_again boolean default false) returns int language plpgsql security definer set search_path = public as $$
declare s jsonb; i int; st int; n int := 0; sr public.timeline_stages; sd int; fr text; ttl text; dy date; late boolean; hd boolean; r int; used uuid[] := '{}'; twin uuid;
begin
  for s, i in select e.value, e.o - 1 from jsonb_array_elements(g.steps) with ordinality as e(value, o) order by e.o loop
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    sd := public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    ttl := left(btrim(s->>'title'), 200); fr := coalesce(s->>'from', 'start');
    hd := coalesce(public.timeline_bool(s->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8;
    if p_title is not null and ttl <> p_title then continue; end if;
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = st;
    r := coalesce(sr.time_round, 1);
    select x.id into twin from public.timeline_steps x
      cross join lateral (select coalesce(x.time_round, 1) = r and not (st in (7, 8) and x.time_round is null and coalesce(x.created_at <= t.offer_fell_at, false)) as now,
        x.stage = st and x.title = ttl and x.tpl_day is not distinct from sd and x.tpl_from is not distinct from fr as same) z
      where x.timeline_id = t.id and x.segment is not null and x.id <> all (used)
        and case when x.segment <> g.key then z.now and z.same and not (x.segment = any (t.segments)) and (x.done_at is not null or x.edited)
          else (z.now or (x.hidden and not hd and x.done_at is null and st not in (7, 8)))
            and (z.same or (x.position = i and (x.stage = st or x.edited) and (x.title = ttl or (x.tpl_day is not distinct from sd and x.tpl_from is not distinct from fr))
              -- not one that has its own place in the template
              and not exists (select 1 from jsonb_array_elements(g.steps) e where e->>'stage' = x.stage::text and left(btrim(e->>'title'), 200) = x.title
                and (e->>'day')::int is not distinct from x.tpl_day and coalesce(e->>'from', 'start') is not distinct from x.tpl_from))) end
      order by (x.segment = g.key) desc, z.now desc, z.same desc, (x.position = i) desc, x.position, x.id limit 1;
    if found then used := used || twin; continue; end if;
    if p_again and not exists (select 1 from public.timeline_steps x where x.timeline_id = t.id and (x.segment = g.key or x.segment <> all (t.segments)) and coalesce(x.time_round, 1) < r
      and x.stage = any (case when st <= 2 then '{1,2}' when st = 3 then '{3}' when st <= 6 then '{4,5,6}' when st <= 8 then '{7,8}' else '{9}' end::int[])) then continue; end if;
    dy := timeline_step_day(st, sr.starts_on, sr.ends_on, sd, s->>'from');
    late := st in (4, 5) and t.stage >= 6;
    if late and dy <= public.timeline_today() then dy := null; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, segment, tpl_day, tpl_from, after_campaign, position, created_by, time_round)
      values (t.id, st, ttl, dy, left(coalesce(s->>'time', ''), 20), hd, g.key, sd, fr, late, i, p_by, r) returning id into twin;
    used := used || twin; n := n + 1;
  end loop;
  return n;
end $$;
-- 075's, with its steps put in by the function above. A template that stayed on while the home came back (a whole-home template chosen again)
-- gives this time round the steps it hasn't got; otherwise, on already, nothing changes, as before
create or replace function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; so date; again boolean := p_key = any (t.segments);
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  perform public.timeline_round_open(t, g);
  if again and not exists (select 1 from public.timeline_steps x join public.timeline_stages s on s.timeline_id = x.timeline_id and s.stage = x.stage
    where x.timeline_id = t.id and (x.segment = p_key or x.segment <> all (t.segments)) and coalesce(x.time_round, 1) < coalesce(s.time_round, 1)) then return 0; end if;
  -- the template was checked when saved; read each value through the plain-words checks all the same
  perform public.timeline_template_check('segment', jsonb_build_object('steps', g.steps, 'method', g.method));
  n := public.timeline_segment_steps(t, g, p_by, null, again);
  if again and n = 0 then return 0; end if;
  m := g.method->>'method';
  if m is not null and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = 5;
    fin := null; d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if timeline_is_ult(m) then
      if coalesce(g.method->>'from', 'end') = 'end' and sr.ends_on is not null then fin := ((sr.ends_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
      elsif coalesce(g.method->>'from', 'end') = 'start' and sr.starts_on is not null then fin := ((sr.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    end if;
    -- a new run's proposed finish is still to come and never before the run starts (after a swap at Negotiate the template's day can
    -- already be gone). From Negotiate on, Campaign's end is only the day the campaign stopped, so a finish landing today is not
    -- proposed either, whatever the hour
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  if not again then update public.property_timelines set segments = segments || p_key where id = t.id; end if;
  return n;
end $$;

-- one picker: the part's template swapped for another (null: none), by 073's own segment rules, so his own, changed and ticked steps stay
-- and no date moves. The photos plan names the shoot itself, so the campaign's plain "Photos and media" step makes way for it, and comes back
-- when the photos plan comes off. All or nothing. The timeline as it was is kept for the Undo below, with an id for this pick (undo in the
-- answer; null when nothing changed); its own last batch is left alone
create function public.agent_campaign_part(p_timeline uuid, p_part text, p_key text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; k text; n int := 0; ph int := 0; off_photos boolean := false; me text := public.timeline_me(); was jsonb; now_is jsonb; pick uuid := gen_random_uuid();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_part is null or p_part not in ('prep', 'photos', 'market', 'settle') then raise exception 'Choose Preparation, Photos and media, On the market or Offers and settlement'; end if;
  t := public.timeline_take(p_timeline);
  if p_key is not null and not exists (select 1 from public.timeline_templates g where g.key = p_key and g.part = p_part and g.kind = 'segment' and g.archived_at is null) then raise exception 'That template isn''t on your list for this part'; end if;
  was := public.timeline_state(t.id);
  foreach k in array t.segments loop
    if k is distinct from p_key and exists (select 1 from public.timeline_templates g where g.key = k and g.part = p_part) then
      perform public.timeline_segment_off(t.id, k); off_photos := off_photos or p_part = 'photos';
    end if;
  end loop;
  select * into t from public.property_timelines where id = t.id;
  if p_key is not null then n := public.timeline_segment_put(t, p_key, me); end if;
  if exists (select 1 from public.property_timelines x, unnest(x.segments) u join public.timeline_templates g on g.key = u and g.part = 'photos' where x.id = t.id) then
    delete from public.timeline_steps s using public.timeline_templates g where g.key = s.segment and g.part = 'market' and s.timeline_id = t.id and s.title = 'Photos and media' and s.done_at is null and not s.edited;
    get diagnostics ph = row_count;
  elsif off_photos then
    perform public.timeline_segment_steps(t, g, me, 'Photos and media') from public.timeline_templates g where g.key = any (t.segments) and g.part = 'market';
  end if;
  now_is := public.timeline_state(t.id);
  if now_is is distinct from was then
    update public.property_timelines set campaign_undo = jsonb_build_object('id', pick, 'part', p_part, 'before', was, 'after', md5(now_is::text)) where id = t.id;
  end if;
  return jsonb_build_object('ok', true, 'steps', n, 'photos', ph, 'undo', case when now_is is distinct from was then pick end);
end $$;
-- Undo of the last pick: the steps, method and templates exactly as they were, or, once anything on the timeline has changed since, nothing.
-- p_pick: which pick the screen means, so one device never takes back another's
create function public.agent_campaign_part_undo(p_timeline uuid, p_pick uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline); b := t.campaign_undo->'before';
  if b is null then raise exception 'There is nothing to undo here'; end if;
  if t.campaign_undo->>'id' is distinct from p_pick::text then raise exception 'Another choice has been made since, perhaps on another device, so this one can''t be undone. Nothing was changed. Open this page again to see what is there now'; end if;
  if md5(public.timeline_state(t.id)::text) is distinct from t.campaign_undo->>'after' then raise exception 'The timeline has changed since, so it can''t all be put back as it was. Nothing was changed. You can choose the template again yourself'; end if;
  delete from public.timeline_steps x where x.timeline_id = t.id and not exists (select 1 from jsonb_array_elements(b->'steps') e where e->>'id' = x.id::text);
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'steps') e
    where not exists (select 1 from public.timeline_steps x where x.id::text = e->>'id');
  -- the time rounds, where the pick started a new one
  update public.timeline_steps x set time_round = (e->>'time_round')::smallint, round_was = nullif(e->'round_was', 'null') from jsonb_array_elements(b->'steps') e
    where x.timeline_id = t.id and x.id::text = e->>'id' and (x.time_round is distinct from (e->>'time_round')::smallint or x.round_was is distinct from nullif(e->'round_was', 'null'));
  update public.timeline_stages x set time_round = (e->>'time_round')::smallint, ran_to = (e->>'ran_to')::date, round_was = nullif(e->'round_was', 'null') from jsonb_array_elements(b->'stages') e
    where x.timeline_id = t.id and x.stage = (e->>'stage')::int
      and (x.time_round is distinct from (e->>'time_round')::smallint or x.ran_to is distinct from (e->>'ran_to')::date or x.round_was is distinct from nullif(e->'round_was', 'null'));
  delete from public.timeline_methods where timeline_id = t.id;
  insert into public.timeline_methods select (jsonb_populate_record(null::public.timeline_methods, e)).* from jsonb_array_elements(b->'methods') e;
  update public.property_timelines set segments = (jsonb_populate_record(null::public.property_timelines, b->'timeline')).segments, campaign_undo = null where id = t.id;
  if public.timeline_state(t.id) is distinct from b then raise exception 'It couldn''t all be put back as it was, so nothing was changed'; end if;
  return jsonb_build_object('ok', true, 'part', t.campaign_undo->'part');
end $$;

-- does an extra item's name read like a price, a percentage or a fee? Such a name is held back from the sellers, and Tim is told. A money sign or
-- word does it; otherwise every number in the name has to be known for something else, and one that isn't is held back: 85 can't be told apart
-- from a price. What is known is taken out in turn (a bar goes in its place, so two pieces never run together): the video, tour and paper
-- names; dates and times; sizes; how long (95 an hour or a day is a price, not a length); how many of what (300 letterbox flyers, brochures x 200); and a lone 1 to 9. Internal
create function public.campaign_extra_priced(p_name text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text := normalize(coalesce(p_name, ''), nfkc); r text;
  big constant text := '(eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)';
  word constant text := '(one|two|three|four|five|six|seven|eight|nine|ten|' || big || ')';
  num constant text := '(\d{1,3}(,\d{3})+|\d+|' || word || '([ -](and )?' || word || ')*)';
  sort constant text := '((letterbox|colour|printed|glossy|a[0-6]|dl|3d|extra|large|small|professional|twilight|drone|aerial|social|street|corflute|sale|directional) ){0,3}';
  thing constant text := '(flyers?|brochures?|letters?|postcards?|cards?|leaflets?|booklets?|magazines|posters|prints|copies|homes|households|letterboxes|signs|signboards|boards|photoboards|flags|banners|photos?|images?|videos|clips|reels|posts|stories|ads|emails|words|views|impressions)';
begin
  x := regexp_replace(x, '\s+', ' ', 'g');
  if x ~ '[$£€¥¢%@]' or x ~* '\m(per\s?cents?|percent(age)?s?|pct|gst|fees?|commissions?|costs?|costing|prices?|priced|pricing|discount(s|ed)?|dollars?|bucks|cents?|nzd|aud|charges?|charged|surcharges?|quoted?|rebates?|refunds?|deposits?)\M'
     or x ~* ('\m' || num || ' ?(each|ea|apiece|per|grand)\M')                      -- 95 each
     or x ~* ('\m' || num || ' ?(x )?' || sort || thing || ' ?x ?\d') then return true; end if;   -- 2 signs x 95
  -- a year straight after its month or season is a year ("Magazine March 2027"); on its own it could be a price, so "Sign 2027" is held
  x := regexp_replace(x, '\m(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|spring|summer|autumn|winter)[.,]? (?:202[6-9]|203[0-5])\M(?![.,:/]?\d)', '\1', 'gi');
  foreach r in array array[
    '\m360 ?(°|degrees?\M)', '\m360 (virtual )?(tours?|videos?|photos?|views?|walk)\M', '\m[48] ?k (video|drone|film|footage|photo|tour|walk)', '\m(video|film|footage|drone)s?,? (in )?[48] ?k\M',
    '\m([12]?\d|3[01])(st|nd|rd|th)?( of)? (jan(uary)?|feb(ruary)?|mar(ch)?|apr(il)?|may|june?|july?|aug(ust)?|sept?(ember)?|oct(ober)?|nov(ember)?|dec(ember)?)\M', '\m\d{1,2}(st|nd|rd|th)\M', '\m(1[0-2]|[1-9])([:.][0-5]\d)? ?(am|pm)\M',
    '\m\d+(\.\d+)? ?(mm|cm|m)? ?x ?\d+(\.\d+)? ?(mm|cm|m|metres?)\M', '\m\d+ ?(mm|cm|m2|sqm)\M', '\m\d{1,2}[ -]?(m|km|metres?)\M', '\m1 ?[/⁄] ?[248]\M',
    '\m\d{1,2}(\.\d)?[ -]?(seconds?|secs?|minutes?|mins?|sided)\M', '\m([1-9]|1\d|2[0-4])(\.\d)?[ -]?(hours?|hrs?)\M', '\m([1-9]|[12]\d|3[01]|60|90)[ -]?(days?|weeks?|months?)\M', '\m([1-9]|[1-3]\d|4[0-8])[ -]?pages?\M',
    '\m' || num || ' ?(x )?' || sort || thing || '\M', '\m' || thing || ' ?x ?' || num || '\M', '\ma[0-6]\M', '\m[23]d\M', '\mmp4\M', '\m(720|1080)p\M', '(^|[^\d.,:/])[1-9]\M(?![.,:/]?[\d|]| k\M)'] loop
    x := regexp_replace(x, r, '|', 'gi');
  end loop;
  return x ~ '\d' or x ~* ('\m' || big || '\M');
end $$;

create function public.campaign_extras_held(p_package jsonb) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg(e.v->>'name' order by e.i), '[]'::jsonb) from jsonb_array_elements(coalesce(p_package->'extras', '[]'::jsonb)) with ordinality e(v, i) where public.campaign_extra_priced(e.v->>'name') $$;

-- the marketing package chosen before an agreement: rebuilt from the keys the builder uses, no more. p_was is the package as the screen last
-- had it: when another device has saved a different one since, nothing is saved and the newer one comes back, for Tim to choose
create function public.agent_campaign_package(p_timeline uuid, p_package jsonb, p_was jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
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
  if t.campaign_package is distinct from nullif(p_was, 'null'::jsonb) and t.campaign_package is distinct from o then return jsonb_build_object('ok', false, 'stale', true, 'package', t.campaign_package); end if;
  update public.property_timelines set campaign_package = o where id = t.id and campaign_package is distinct from o;
  return jsonb_build_object('ok', true, 'package', o, 'held', public.campaign_extras_held(o));
end $$;

-- the calendar link's key while a campaign is shared: nobody reads this table but the functions below
create table public.campaign_calendars (
  timeline_id uuid primary key references public.property_timelines(id) on delete cascade,
  key text not null unique check (key ~ '^[A-Za-z0-9_-]{43}$'),
  made_at timestamptz not null default now(),
  off_at timestamptz                              -- an owner was taken off the file then, so the key changed: until Tim says the others have it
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
  update public.campaign_calendars set key = public.offer_token(), made_at = now(), off_at = null where timeline_id = t.id and t.campaign_shared_at is not null returning key into k;
  if k is null then raise exception 'Share the campaign with them first'; end if;
  insert into public.property_events (property_id, actor, kind, detail) values (t.property_id, public.timeline_me(), 'campaign_calendar_new', jsonb_build_object('timeline', t.id, 'cycle', t.cycle));
  return jsonb_build_object('ok', true, 'calendar', k);
end $$;
-- "I've given it to them": the note about the changed link goes
create function public.agent_campaign_calendar_told(p_timeline uuid) returns void language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.campaign_calendars set off_at = null where timeline_id = t.id;
end $$;
-- is this the same name or email, or one with a small slip put right? One letter added, dropped or changed, or two next to each other the
-- wrong way round: what is left once the start and the end they share are taken off. The first letter is never the slip. Internal
create function public.campaign_same_or_slip(a text, b text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text := lower(regexp_replace(btrim(coalesce(a, '')), '\s+', ' ', 'g')); y text := lower(regexp_replace(btrim(coalesce(b, '')), '\s+', ' ', 'g'));
begin
  if x = y then return true; end if;
  if x = '' or y = '' or left(x, 1) <> left(y, 1) then return false; end if;
  while x <> '' and y <> '' and left(x, 1) = left(y, 1) loop x := substr(x, 2); y := substr(y, 2); end loop;
  while x <> '' and y <> '' and right(x, 1) = right(y, 1) loop x := left(x, -1); y := left(y, -1); end loop;
  return (length(x) <= 1 and length(y) <= 1) or (length(x) = 2 and x = reverse(y));
end $$;
-- is this the same owner, their name put right or filled in? A slip, or a middle name (or its initial) added or left out: the first and last
-- words are the same, and the shorter name's middle words are all in the longer one, in the same order. The names of trusts and companies
-- share their first and last words ("The ... Family Trust"), so there every word has to be the same; so do any numbers, always. Internal
create function public.campaign_same_owner(a text, b text) returns boolean language plpgsql immutable set search_path = public as $$
declare x text[]; y text[]; w text; i int := 2; ok boolean;
begin
  if regexp_replace(coalesce(a, ''), '\D', '', 'g') <> regexp_replace(coalesce(b, ''), '\D', '', 'g') then return false; end if;
  if public.campaign_same_or_slip(a, b) then return true; end if;
  x := array_replace(string_to_array(public.norm_name(regexp_replace(a, '[.,()''’]', '', 'g')), ' '), 'ltd', 'limited');
  y := array_replace(string_to_array(public.norm_name(regexp_replace(b, '[.,()''’]', '', 'g')), ' '), 'ltd', 'limited');
  if x = y then return true; end if;
  if (x || y) && '{trust,trusts,trustee,trustees,limited,company,co,inc,incorporated,corp,corporation,holding,holdings,partnership,estate,nominee,nominees,properties,investment,investments,group,society,foundation,llp,lp}'::text[] then return false; end if;
  if cardinality(x) > cardinality(y) then select y, x into x, y; end if;
  if cardinality(x) < 2 or x[1] <> y[1] or x[cardinality(x)] <> y[cardinality(y)] then return false; end if;
  foreach w in array x[2:cardinality(x) - 1] loop
    ok := false;
    while not ok and i < cardinality(y) loop
      ok := w = y[i] or (length(w) = 1 and left(y[i], 1) = w) or (length(y[i]) = 1 and left(w, 1) = y[i]); i := i + 1;
    end loop;
    if not ok then return false; end if;
  end loop;
  return true;
end $$;
-- an owner taken off the file (set aside as former, deleted, or the row given to someone else): their calendar link stops at once, because the
-- one key everyone shares changes. An OK given for an earlier round's buyer plan is asked for again too. It never stops the change itself (an
-- agreement being countersigned can be what sets someone aside): a slip is kept in shared_record_log, as 073's triggers do, without the key.
-- It also notes when a row's name and its email were each given to someone else (campaign_owner_new, for campaign_buyers_before below). A slip
-- put right, a middle name added, or an email filled in is not that; where there was no email (or no name) to go by, the other says it alone
create function public.campaign_person_off() returns trigger language plpgsql security definer set search_path = public as $$
declare tid uuid; cyc int; nn boolean := false; ne boolean := false; mk jsonb := '{}'::jsonb;
begin
  -- two doubled homes joined (097): the row keeps the day it was made, so its arrival is noted on the home it came to. They weren't an owner
  -- there when its buyer plan began, and an OK given before another owner came is asked for again. The part they had before is what counts: a
  -- home with something signed, sent or shared takes an owner in as a contact. If this can't be noted the join stops, and Tim taps again
  if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id then
    update public.property_timelines set campaign_buyers_ok_at = case when old.role = 'contact' then campaign_buyers_ok_at end, campaign_owner_new = campaign_owner_new || jsonb_build_object(new.id::text, coalesce(campaign_owner_new->(new.id::text), '{}'::jsonb)
        || jsonb_build_object('owner', clock_timestamp(), 'came', clock_timestamp())) where property_id = new.property_id and closed_at is null;
  end if;
  if not exists (select 1 from public.properties where id = old.property_id) then return null; end if;
  if tg_op = 'UPDATE' and new.property_id is not distinct from old.property_id then
    begin
      nn := btrim(old.legal_name) <> '' and not public.campaign_same_owner(old.legal_name, new.legal_name);
      ne := btrim(old.email) <> '' and not public.campaign_same_or_slip(old.email, new.email);
      if btrim(old.email) = '' then ne := nn; elsif btrim(old.legal_name) = '' then nn := ne; end if;
      if nn then mk := mk || jsonb_build_object('name', clock_timestamp()); end if;
      if ne then mk := mk || jsonb_build_object('email', clock_timestamp()); end if;
      if old.role = 'contact' and new.role = 'owner' then mk := mk || jsonb_build_object('owner', clock_timestamp()); end if;
      if mk <> '{}'::jsonb then
        update public.property_timelines set campaign_owner_new = campaign_owner_new || jsonb_build_object(old.id::text, coalesce(campaign_owner_new->(old.id::text), '{}'::jsonb) || mk)
          where property_id = old.property_id and closed_at is null;
        update public.property_timelines set campaign_buyers_ok_at = null
          where property_id = old.property_id and closed_at is null and campaign_buyers_ok_at is not null and (nn or ne) and campaign_owner_new->(old.id::text) ?& array['name', 'email'];
      end if;
    exception when others then
      insert into public.shared_record_log (what, detail) values ('campaign_person_off', jsonb_build_object('property', old.property_id, 'error', sqlerrm));
    end;
  end if;
  if old.role = 'former' then return null; end if;
  if tg_op = 'UPDATE' and new.role <> 'former' and new.property_id is not distinct from old.property_id
     and (lower(btrim(new.email)) = lower(btrim(old.email)) or lower(btrim(new.legal_name)) = lower(btrim(old.legal_name))) then return null; end if;
  begin
    if tg_op = 'DELETE' or new.role = 'former' or new.property_id is distinct from old.property_id then
      update public.property_timelines set campaign_buyers_ok_at = null where property_id = old.property_id and closed_at is null and campaign_buyers_ok_at is not null;
    end if;
    -- someone with no email or sign-in could never open it, and the same email still on the file is the same person entered twice
    if btrim(old.email) = '' and old.user_id is null then return null; end if;
    if btrim(old.email) <> '' and exists (select 1 from public.property_people pp where pp.property_id = old.property_id and pp.role <> 'former' and lower(btrim(pp.email)) = lower(btrim(old.email))) then return null; end if;
    update public.campaign_calendars k set key = public.offer_token(), made_at = now(), off_at = now() from public.property_timelines t
      where t.id = k.timeline_id and t.property_id = old.property_id and t.closed_at is null returning t.id, t.cycle into tid, cyc;
    if tid is not null then
      insert into public.property_events (property_id, actor, kind, detail) values (old.property_id, public.timeline_me(), 'campaign_calendar_new', jsonb_build_object('timeline', tid, 'cycle', cyc, 'why', 'owner_off'));
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('campaign_person_off', jsonb_build_object('property', old.property_id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger campaign_person_off after delete or update of role, email, legal_name, property_id on public.property_people for each row execute function public.campaign_person_off();
-- 073's, with that note: Home says it wherever the owner was taken off
create or replace function public.agent_timelines_brief(p_properties uuid[] default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('timeline_id', t.id, 'property_id', t.property_id, 'address', p.address, 'stage', t.stage,
      'profile_only', p.profile_only, 'link_off_at', (select k.off_at from public.campaign_calendars k where k.timeline_id = t.id), 'suggestion', public.timeline_suggestion(t),
      'comments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'words', c.words, 'stage', c.stage, 'at', c.at) order by c.at), '[]'::jsonb)
        from public.timeline_comments c where c.timeline_id = t.id and c.seen_at is null)) order by p.address), '[]'::jsonb)
    from public.property_timelines t join public.properties p on p.id = t.property_id
    where t.closed_at is null and (p_properties is null or t.property_id = any (p_properties))
      and not exists (select 1 from public.record_shelf r where r.kind = 'property' and r.record_id = t.property_id and r.state = 'removed'));
end $$;
-- a calendar app's own door, through the campaign-calendar function only: the key turned into exactly what vendor_timeline_read gives this
-- round's sellers, by the same internal function. Not a key, an old one, one switched off, or an earlier round's: null, all the same
create function public.campaign_calendar_read(p_key text) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) from public.campaign_calendars k join public.property_timelines t on t.id = k.timeline_id
   where k.key = p_key and t.closed_at is null and t.campaign_shared_at is not null $$;

-- was the home's buyer plan (085: one for each property, so it stays when the owners change) started with earlier owners? Before this round
-- began; or none of today's owners was an owner when it was started, though someone was on the file then. Added to the file later, a row whose
-- name and email have both been given to someone else since, a helper (contact) and a helper made an owner since don't count as an owner then.
-- Until Tim says it is right for these owners, its shot list, which can be in the earlier owners' own words, goes to no seller. Internal
create function public.campaign_buyers_before(t public.property_timelines) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.buyer_plans b join public.properties p on p.id = b.property_id where b.property_id = t.property_id
    and (coalesce(b.created_at <= p.cycle_at, false)
      or exists (select 1 from public.property_people o where o.property_id = b.property_id and o.created_at <= b.created_at
             and not coalesce((t.campaign_owner_new->(o.id::text)->>'came')::timestamptz > b.created_at, false))
         and exists (select 1 from public.property_people o where o.property_id = b.property_id and o.role <> 'contact')
         and not exists (select 1 from public.property_people o cross join lateral (select t.campaign_owner_new->(o.id::text) as m) z
           where o.property_id = b.property_id and o.role = 'owner' and o.created_at <= b.created_at
             and not coalesce(least((z.m->>'name')::timestamptz, (z.m->>'email')::timestamptz) > b.created_at and z.m ?& array['name', 'email'], false)
             and not coalesce((z.m->>'owner')::timestamptz > b.created_at, false)))
    and not coalesce(t.campaign_buyers_ok_at > coalesce(p.cycle_at, '-infinity'), false)) $$;
-- Tim's own word for it, or taken back
create function public.agent_campaign_buyers_ok(p_timeline uuid, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  update public.property_timelines set campaign_buyers_ok_at = case when p_on then clock_timestamp() end where id = t.id;
  return jsonb_build_object('ok', true);
end $$;

-- a marketing package chosen in Your campaign, this round or an earlier one
create function public.campaign_package_there(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.property_timelines t where t.property_id = p_property and t.campaign_package is not null) $$;
revoke all on function public.campaign_package_there(uuid) from public, anon, authenticated;

-- ── Joining two doubled homes (097): what is on each side, and what stays behind, name a marketing package too. 097's text, with the lines
-- marked 098
create or replace function public.double_side(p_kind text, p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts; p public.properties; l public.leads; o text[] := '{}'; w int := 0; n int; k int; f text := ''; s text; t record;
begin
  if p_kind = 'person' then
    select * into c from public.crm_contacts where id = p_id;
    for t in select m.value, m.kind, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = 0 then o := o || 'No phone number'::text; end if; n := w;
    for t in select m.value, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind = 'email' order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = n then o := o || 'No email'::text; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.crm_property_links x join public.properties q on q.id = x.property_id where x.contact_id = p_id and x.is_current and x.role in ('owner', 'vendor') and btrim(q.address) <> '';
    if n > 0 then o := o || (case when n = 1 then 'Owns ' || btrim(s) else 'Owns ' || n || ' homes' end); w := w + n; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.property_people x join public.properties q on q.id = x.property_id where x.role <> 'former' and x.contact_id = p_id and not public.property_is_removed(x.property_id);
    if n > 0 then o := o || (case when n = 1 then 'On the file for ' || coalesce(nullif(btrim(s), ''), 'a home with no address yet') else 'On ' || n || ' property files' end); w := w + n * 2; end if;
    select count(*) into n from public.person_links x where x.contact_id = p_id and x.source = 'lawyer_link'; if n > 0 then o := o || ('Lawyer on ' || public.double_n(n, 'file', 'files')); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.contact_id = p_id or g.id in (select x.lead_id from public.lead_people x where x.contact_id = p_id);
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    if btrim(coalesce(c.notes, '')) <> '' then o := o || '1 note'::text; w := w + 1; end if;
    select count(*) into n from public.property_documents x where x.contact_id = p_id and x.archived_at is null; if n > 0 then o := o || public.double_n(n, 'photo or document', 'photos and documents'); w := w + n; end if;
    if exists (select 1 from public.report_signups x where x.contact_id = p_id) then o := o || 'Signed up on the sales report'::text; w := w + 1; end if;
    select count(*) into n from public.area_reports x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    if c.marketing_consent = 'opted_out' then o := o || 'No emails from you'::text; end if;
    if c.status = 'do_not_contact' then o := o || 'Do not contact'::text; elsif c.status = 'deceased' then o := o || 'Has died'::text; end if;
    f := public.person_formal(p_id); if f <> '' then o := o || (upper(left(f, 1)) || substr(f, 2)); w := w + 5; end if;
    return jsonb_build_object('id', p_id, 'name', public.person_shown(p_id), 'lines', to_jsonb(o), 'weight', w, 'formal', f);
  elsif p_kind = 'home' then
    select * into p from public.properties where id = p_id;
    if p.profile_only then o := o || 'From a goal, not a property file yet'::text; else w := w + 2; end if;
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_id and d.archived_at is null;
    o := o || (case when n = 0 then 'No photos' else public.double_n(n, 'photo', 'photos') end); if k > 0 then o := o || public.double_n(k, 'document', 'documents'); end if; w := w + n + k;
    select count(*) into n from public.property_people x where x.property_id = p_id and x.role <> 'former'; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.property_id = p_id;
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(*) into n from public.first_visits x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'First visit', 'First visits'); w := w + n * 3; end if;
    select count(*) into n from public.appraisal_views x where x.property_id = p_id and x.status <> 'sent' and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = x.id and r.state = 'removed'); if n > 0 then o := o || public.double_n(n, 'draft appraisal', 'draft appraisals'); w := w + n * 2; end if;
    select count(*) into n from public.agreements x where x.property_id = p_id and x.status = 'draft' and x.sent_at is null; if n > 0 then o := o || public.double_n(n, 'draft agreement', 'draft agreements'); w := w + n * 2; end if;
    if public.home_holds(p_id, 'buyers') then o := o || 'Buyer plan'::text; w := w + 2; end if;
    if public.campaign_package_there(p_id) then o := o || 'Marketing package'::text; w := w + 2; end if;   -- 098
    select count(*) into n from public.area_reports x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    f := public.home_block_short(p_id); if f <> '' then o := o || f; w := w + 20; end if;
    return jsonb_build_object('id', p_id, 'name', btrim(p.address), 'lines', to_jsonb(o), 'weight', w, 'formal', f, 'file', not p.profile_only);
  end if;
  select * into l from public.leads where id = p_id;
  o := o || ('Started ' || public.shelf_day(l.created_at));
  if btrim(l.came_from) <> '' then o := o || left(l.came_from, 80); end if;
  select x.title, x.due_at into t from public.crm_tasks x where x.lead_id = p_id and x.done_at is null;
  if found then o := o || ('Next step: ' || left(t.title, 80) || coalesce(', ' || public.shelf_day(t.due_at), '')); w := w + 2; else o := o || 'No next step'::text; end if;
  select count(*) into n from public.lead_people x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
  select count(distinct x.communication_id) into n from public.crm_communication_links x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
  select count(*) into n from public.crm_tasks x where x.lead_id = p_id and x.done_at is not null; if n > 0 then o := o || public.double_n(n, 'step done', 'steps done'); w := w + n; end if;
  select count(*) + case when btrim(l.notes) <> '' then 1 else 0 end into n from public.property_notes x where x.lead_id = p_id and x.removed_at is null; if n > 0 then o := o || public.double_n(n, 'note', 'notes'); w := w + n; end if;
  select count(*) into n from public.area_reports x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
  if exists (select 1 from public.crm_profiles x where x.lead_id = p_id and public.want_words(x) <> '') then o := o || 'What they want is filled in'::text; w := w + 2; end if;
  if l.lockedon_added_at is not null then o := o || 'Added to LockedOn'::text; w := w + 1; end if;
  return jsonb_build_object('id', p_id, 'name', public.person_shown(l.contact_id), 'goal', l.kind, 'place', coalesce(nullif(btrim((select q.address from public.properties q where q.id = l.property_id)), ''), btrim(l.place)), 'lines', to_jsonb(o), 'weight', w, 'formal', '');
end $$;
create or replace function public.double_plan(p_kind text, p_keep uuid, p_go uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m text[] := '{}'; s text[] := '{}'; e text[] := '{}'; no text := ''; x text; n int; k int; kn text; gc public.crm_contacts; kc public.crm_contacts; kp public.properties; gp public.properties; gl public.leads; kl public.leads; r record; formal boolean; came text[]; had text[];
begin
  if p_kind = 'person' then
    kn := public.person_shown(p_keep);
    if public.person_formal(p_go) <> '' then no := 'The other record ' || public.person_formal(p_go) || ', so that one must be kept'; end if;
    select * into gc from public.crm_contacts where id = p_go; select * into kc from public.crm_contacts where id = p_keep;
    if btrim(coalesce(gc.notes, '')) <> '' then m := m || 'the note'::text; end if;
    select count(*) filter (where q.kind in ('mobile', 'phone')), count(*) filter (where q.kind = 'email') into n, k from public.crm_contact_methods q where q.contact_id = p_go
       and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.value_norm = q.value_norm and (z.kind = q.kind or (z.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone'))));
    if n > 0 then m := m || public.double_n(n, 'number', 'numbers'); end if; if k > 0 then m := m || public.double_n(k, 'email', 'emails'); end if;
    select count(*) into n from public.leads g where g.contact_id = p_go or g.id in (select y.lead_id from public.lead_people y where y.contact_id = p_go); if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.contact_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.contact_id = p_go and y.lead_id is null and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.property_documents y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'photo or document', 'photos and documents'); end if;
    select count(distinct y.property_id) into n from public.crm_property_links y where y.contact_id = p_go and y.is_current; if n > 0 then m := m || public.double_n(n, 'home they are linked to', 'homes they are linked to'); end if;
    select count(*) into n from public.crm_relationships y where (y.from_contact_id = p_go and y.to_contact_id <> p_keep) or (y.to_contact_id = p_go and y.from_contact_id <> p_keep); if n > 0 then m := m || public.double_n(n, 'person around them', 'people around them'); end if;
    select count(*) into n from public.area_reports y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || 'the sales report sign-up'::text; end if;
    if public.person_join_words(p_go, p_keep) <> '' then s := s || ('Where the two differ, ' || kn || ' keeps what is there and the other goes in the notes: ' || public.person_join_words(p_go, p_keep) || '.'); end if;
    if gc.marketing_consent = 'opted_out' or kc.marketing_consent = 'opted_out' or (kc.marketing_consent = 'opted_in' and (gc.status = 'do_not_contact' or exists (select 1 from public.crm_contact_methods y where y.contact_id = p_go and y.kind = 'email' and y.opted_out_at is not null))) or (gc.status = 'do_not_contact' and kc.status = 'deceased') then s := s || 'One of them said no to emails from you, so that stays a no.'::text; end if;
    if 'deceased' in (gc.status, kc.status) then s := s || 'Stays marked as having died.'::text; elsif 'do_not_contact' in (gc.status, kc.status) then s := s || 'Stays marked do not contact.'::text; end if;
    for r in select split_part(q.address, ',', 1) ad from public.property_people y join public.property_people z on z.property_id = y.property_id and z.contact_id = p_keep and z.role <> 'former' join public.properties q on q.id = y.property_id where y.contact_id = p_go and y.role <> 'former' group by q.address order by q.address loop
      s := s || ('Both are on the file for ' || coalesce(nullif(btrim(r.ad), ''), 'a home with no address yet') || ', so it lists the same person twice until you take one off there.'); end loop;
    e := array(select distinct q.value_norm from public.crm_contact_methods q where q.contact_id in (p_go, p_keep) and q.kind = 'email' and coalesce(q.value_norm, '') <> '' and q.got is distinct from 'found' order by 1);   -- as qa_mine reads them
  elsif p_kind = 'home' then
    select * into gp from public.properties where id = p_go; select * into kp from public.properties where id = p_keep;
    x := public.home_block_short(p_go);
    if x <> '' then no := x || ' (the other one), so that one must be kept';
    elsif kp.profile_only and not gp.profile_only then no := 'The other one is a property file, so that one must be kept';
    elsif public.home_holds(p_go, 'agreement') and not public.home_holds(p_keep, 'agreement') then no := 'The other one has a draft agreement, so that one must be kept';   -- these three write onto their own file as they are saved
    elsif public.home_holds(p_go, 'visit') and not public.home_holds(p_keep, 'visit') then no := 'The other one has a First visit or rooms, so that one must be kept';
    elsif public.home_holds(p_go, 'check') and not public.home_holds(p_keep, 'check') then no := 'The other one has a disclosures check, so that one must be kept';
    elsif public.home_holds(p_go, 'buyers') and not public.home_holds(p_keep, 'buyers') then no := 'The other one has a buyer plan, so that one must be kept'; end if;
    formal := public.property_remove_block(p_keep) <> '';
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_go;
    if n > 0 then m := m || public.double_n(n, 'photo', 'photos'); end if; if k > 0 then m := m || public.double_n(k, 'document', 'documents'); end if;
    select count(*) into n from public.leads g where g.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(*) into n from public.property_people y where y.property_id = p_go and y.role <> 'former' and not public.home_person_there(p_keep, y.id);
    if n > 0 then m := m || public.double_n(n, 'person', 'people'); if formal then s := s || 'People come across as a contact, not an owner, because this file has something signed or sent.'::text; end if; end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' is already on the one you keep, so is not added again.' else ' are already on the one you keep, so are not added again.' end); end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id) and not public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' was taken off the one you keep, so is not added again.' else ' were taken off the one you keep, so are not added again.' end); end if;
    -- a way to reach someone that only the other file has is said, never added for him: an email on a file opens it
    for r in select coalesce(nullif(btrim(g.legal_name), ''), nullif(btrim(g.pref_name), ''), 'Someone on both') nm, case when btrim(coalesce(g.email, '')) <> '' and not bool_or(btrim(coalesce(z.email, '')) <> '') then btrim(g.email) end em,
               case when btrim(coalesce(g.phone, '')) <> '' and not bool_or(btrim(coalesce(z.phone, '')) <> '') then btrim(g.phone) end ph
               from public.property_people g join public.property_people z on z.property_id = p_keep and z.role <> 'former' and ((g.contact_id is not null and z.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(z.email)) = lower(btrim(g.email)))
                 or (btrim(g.legal_name) <> '' and public.norm_name(z.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(z.email) = '')))
              where g.property_id = p_go and g.role <> 'former' group by g.id, g.legal_name, g.pref_name, g.email, g.phone, g.position order by g.position, g.id loop
      if r.em is not null or r.ph is not null then s := s || ('For ' || r.nm || ', the one you keep has no ' || concat_ws(' or ', case when r.em is not null then 'email' end, case when r.ph is not null then 'phone number' end) || '. The other one has ' || concat_ws(' and ', r.em, r.ph) || ': add it yourself if you want it there.'); end if;
    end loop;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.property_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.property_id = p_go and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then m := m || public.double_n(n, 'answer you filled in', 'answers you filled in'); end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then s := s || (case when n = 1 then 'One answer is on both. The other one''s stays' else n || ' answers are on both. The other one''s stay' end || ' on the file in Removed.'); end if;
    select count(*) into n from public.appraisal_views y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'draft appraisal', 'draft appraisals'); end if;
    select count(*) into n from public.area_reports y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    -- only one of these to a home: the one kept keeps its own
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.campaign_package_there(p_go) then s := s || (case when public.campaign_package_there(p_keep) then 'Both have a marketing package. The other one''s stays on the file in Removed.'
      else 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' end); end if;   -- 098
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
    -- who could open the one he keeps once signed in: said whenever the join adds an email to it, by a person or by the appointment
    had := array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_keep and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' union select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_keep and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity'));
    came := coalesce(came, '{}') || array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_go and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' and not public.home_person_there(p_keep, y.id));
    if not came <@ had then e := array(select distinct x1 from unnest(had || came) x1 order by 1); end if;
    if no = '' and public.home_holds(p_go, 'check') then s := s || 'Both have a disclosures check. The other one''s stays on the file in Removed.'::text; end if;
    select count(*) into n from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_go;
    if n > 0 then s := s || ('Each has its own timeline. The other one''s, with ' || public.double_n(n, 'step', 'steps') || ', stays on the file in Removed.'); end if;
    if exists (select 1 from public.property_fact_values y where y.property_id = p_go) or exists (select 1 from public.council_lookups y where y.property_id = p_go) or gp.found <> '{}'::jsonb
       or gp.description <> '{}'::jsonb or gp.disclosures <> '{}'::jsonb or btrim(coalesce(gp.title_ref, '')) <> '' then
      s := s || 'The facts about the home (rooms, title, council details) stay as they are on the one you keep. The other one''s stay on the file in Removed.'::text; end if;
    if public.sales_prop_key(gp.address) is not null and public.sales_prop_key(kp.address) is null and exists (select 1 from public.property_notes y where y.prop_key = public.sales_prop_key(gp.address) and y.removed_at is null) then
      s := s || 'The one you keep has no suburb. Its notes are kept under the full address, so add the suburb to see them there.'::text; end if;
  else
    select * into gl from public.leads where id = p_go; select * into kl from public.leads where id = p_keep;
    if btrim(gl.notes) <> '' or btrim(gl.said) <> '' then m := m || 'the notes'::text; end if;
    select count(*) into n from public.property_notes y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'note about the home', 'notes about the home'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.lead_id = p_go and y.done_at is not null; if n > 0 then m := m || public.double_n(n, 'step done', 'steps done'); end if;
    if exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null) then
      if exists (select 1 from public.crm_tasks y where y.lead_id = p_keep and y.done_at is null) then s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'the next step'::text; end if; end if;
    select count(*) into n from public.lead_people y where y.lead_id = p_go and not exists (select 1 from public.lead_people z where z.lead_id = p_keep and z.contact_id = y.contact_id); if n > 0 then m := m || public.double_n(n, 'more person', 'more people'); end if;
    if exists (select 1 from public.crm_profiles y where y.lead_id = p_go and public.want_words(y) <> '') then
      if exists (select 1 from public.crm_profiles y where y.lead_id = p_keep) then s := s || 'Both say what they want. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'what they want'::text; end if; end if;
    select count(*) into n from public.area_reports y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    if gl.lockedon_added_at is not null then s := s || 'Nothing on LockedOn changes.'::text; end if;
  end if;
  if no = '' then
    x := public.double_strangers(p_kind, p_go);
    if x <> '' then no := 'The other one is also used by something newer that joining doesn''t know about yet (' || x || '), so it can''t be joined into this one'; end if;
  end if;
  return jsonb_build_object('ok', no = '', 'why', no, 'moves', to_jsonb(m), 'stays', to_jsonb(s), 'emails', to_jsonb(e));
end $$;
revoke all on function public.double_side(text, uuid), public.double_plan(text, uuid, uuid) from public, anon, authenticated;

-- ── Removing a property file (096): its list of what goes names a marketing package too, and its mark notices one that changed. 096's text,
-- with the three lines marked 098
create or replace function public.property_goes_with(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare o jsonb := '[]'::jsonb; ids text := ''; n int; s text; nms jsonb; k int; g int; p public.properties;
begin
  select count(*), string_agg(f.id::text, ',' order by f.id) into n, s from public.first_visits f where f.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'visits', 'n', n, 'text', n || case when n = 1 then ' First visit' else ' First visits' end); end if; ids := ids || '|v' || coalesce(s, '');
  select count(*), string_agg(r.id::text, ',' order by r.id) into n, s from public.property_rooms r where r.property_id = p_id and r.archived_at is null and r.first_visit_id is null;
  if n > 0 then o := o || jsonb_build_object('key', 'rooms', 'n', n, 'text', n || case when n = 1 then ' room' else ' rooms' end); end if; ids := ids || '|r' || coalesce(s, '');
  select count(*), string_agg(v.id::text, ',' order by v.id) into n, s from public.appraisal_views v where v.property_id = p_id and v.status <> 'sent'
     and not exists (select 1 from public.record_shelf x where x.kind = 'appraisal' and x.record_id = v.id and x.state = 'removed');
  if n > 0 then o := o || jsonb_build_object('key', 'appraisals', 'n', n, 'text', n || case when n = 1 then ' draft appraisal' else ' draft appraisals' end); end if; ids := ids || '|a' || coalesce(s, '');
  select count(*), string_agg(a.id::text, ',' order by a.id) into n, s from public.agreements a where a.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'agreements', 'n', n, 'text', n || case when n = 1 then ' draft agreement' else ' draft agreements' end); end if; ids := ids || '|g' || coalesce(s, '');
  select count(*), string_agg(l.id::text, ',' order by l.id) into n, s from public.prelistings l where l.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'appointments', 'n', n, 'text', n || case when n = 1 then ' appointment' else ' appointments' end); end if; ids := ids || '|p' || coalesce(s, '');
  select count(*), string_agg(i.id::text, ',' order by i.id) into n, s from public.property_inspections i where i.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'checks', 'n', n, 'text', n || case when n = 1 then ' disclosures check' else ' disclosures checks' end); end if; ids := ids || '|i' || coalesce(s, '');
  select count(*) filter (where public.buyer_plan_there(p_id)), max(b.version::text) || coalesce((select string_agg(q.id::text || coalesce(q.removed_at::text, ''), ',' order by q.id) from public.buyer_profiles q where q.property_id = p_id), '') into n, s from public.buyer_plans b where b.property_id = p_id;   -- 085
  if n > 0 then o := o || jsonb_build_object('key', 'buyers', 'n', 1, 'text', '1 buyer plan'); end if; ids := ids || '|b' || coalesce(s, '');
  select count(*), string_agg(t.id::text, ',' order by t.id) into n, s from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'steps', 'n', n, 'text', n || case when n = 1 then ' timeline step' else ' timeline steps' end); end if; ids := ids || '|t' || coalesce(s, '');
  -- 098: a marketing package chosen in Your campaign (once a campaign has been shared, its history keeps the file)
  select count(*), string_agg(md5(tl.campaign_package::text), ',' order by tl.id) into n, s from public.property_timelines tl where tl.property_id = p_id and tl.campaign_package is not null;
  if n > 0 then o := o || jsonb_build_object('key', 'package', 'n', 1, 'text', '1 marketing package'); end if; ids := ids || '|m' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(d.title), ''), nullif(btrim(d.kind), ''), d.name), 120) order by d.created_at, d.id) filter (where d.archived_at is null), '[]'::jsonb)
    into n, s, nms from public.property_documents d where d.property_id = p_id and d.kind is distinct from 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'documents', 'n', n, 'text', n || case when n = 1 then ' document you filed' else ' documents you filed' end, 'short', n || case when n = 1 then ' document' else ' documents' end, 'names', nms); end if;
  ids := ids || '|d' || coalesce(s, '');
  select count(*) filter (where d.archived_at is null), string_agg(d.id::text || coalesce(d.archived_at::text, ''), ',' order by d.id)
    into n, s from public.property_documents d where d.property_id = p_id and d.kind = 'Photo';
  if n > 0 then o := o || jsonb_build_object('key', 'photos', 'n', n, 'text', n || case when n = 1 then ' photo' else ' photos' end); end if; ids := ids || '|f' || coalesce(s, '');
  -- the people named on it, with the email each could open it with, and what is recorded about the home
  select count(*), string_agg(md5(concat_ws('~', y.id, y.role, y.legal_name, y.pref_name, y.email, y.phone)), ',' order by y.id),
         coalesce(jsonb_agg(left(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), 'No name') || case when btrim(y.email) <> '' then ' (' || btrim(y.email) || ')' else '' end, 160) order by y.position, y.id), '[]'::jsonb)
    into n, s, nms from public.property_people y where y.property_id = p_id and y.role <> 'former';
  if n > 0 then o := o || jsonb_build_object('key', 'people', 'n', n, 'text', n || case when n = 1 then ' person named on it' else ' people named on it' end, 'short', n || case when n = 1 then ' person' else ' people' end, 'names', nms); end if;
  ids := ids || '|n' || coalesce(s, '');
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.qa_answers y where y.property_id = p_id;
  if n > 0 then o := o || jsonb_build_object('key', 'answers', 'n', n, 'text', n || case when n = 1 then ' answer you filled in' else ' answers you filled in' end, 'short', n || case when n = 1 then ' answer' else ' answers' end); end if;
  ids := ids || '|q' || coalesce(s, '');
  select * into p from public.properties where id = p_id;
  select count(*), string_agg(y.id::text, ',' order by y.id) into n, s from public.property_fact_values y where y.property_id = p_id;
  if n > 0 or p.description <> '{}'::jsonb or p.found <> '{}'::jsonb or p.disclosures <> '{}'::jsonb or p.ownership <> '{}'::jsonb or btrim(concat_ws('', p.title_ref, p.legal_description, p.owners_on_title)) <> '' then
    o := o || jsonb_build_object('key', 'facts', 'n', 1, 'text', 'What is recorded about the home', 'short', 'facts about the home'); end if;
  ids := ids || '|h' || md5(concat_ws('~', s, p.description, p.found, p.disclosures, p.ownership, p.title_ref, p.legal_description, p.owners_on_title)) || '|l' || coalesce((select string_agg(l.id::text || l.status, ',' order by l.id) from public.leads l where l.property_id = p_id), '');
  -- what stays: touches are never on the list (Tim's diary rule), and a goal keeps its own page
  select count(distinct x.communication_id) into k from public.crm_communication_links x where x.property_id = p_id or x.lead_id in (select l.id from public.leads l where l.property_id = p_id);
  select count(*) into g from public.leads l where l.property_id = p_id and l.status = 'open';
  select count(*) into n from public.area_reports r where r.property_id = p_id and r.status in ('ready', 'sent');   -- 086: made already, with a link that opens
  return jsonb_build_object('goes', o, 'touches', k, 'goals', g, 'reports', n, 'seen', md5(ids));
end $$;
revoke all on function public.property_goes_with(uuid) from public, anon, authenticated;

-- what a seller may see of the campaign: the timeline's own answer (timeline_seller_view: nothing hidden, no note, no comment), the photo
-- shot list from the buyers chosen in this round, and what is in the package: which one, how many of each item, and the extras by name.
-- Never a price, the price band (the home's worth), a Trade Me line's own id (which gives the band away) or an extra whose name reads like a
-- price; and the calendar link's key while it is shared. One answer, two doors. Internal
create function public.campaign_seller_view(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select public.timeline_seller_view(t) || jsonb_build_object('shared', t.campaign_shared_at is not null,
    'calendar', (select k.key from public.campaign_calendars k where k.timeline_id = t.id and t.campaign_shared_at is not null),
    'shots', case when public.campaign_buyers_before(t) then '[]'::jsonb else coalesce((select b.shots from public.buyer_plans b where b.property_id = t.property_id), '[]'::jsonb) end,
    'package', case when t.campaign_package is not null then jsonb_build_object('pkg', t.campaign_package->'pkg',
      'items', (select coalesce(jsonb_object_agg(case when i.key ~ '^tm_' then 'tm' else i.key end, i.value), '{}'::jsonb) from jsonb_each(t.campaign_package->'items') i),
      'extras', (select coalesce(jsonb_agg(jsonb_build_object('name', e.v->'name') order by e.i), '[]'::jsonb) from jsonb_array_elements(coalesce(t.campaign_package->'extras', '[]'::jsonb)) with ordinality e(v, i)
        where e.v->>'name' <> '' and not public.campaign_extra_priced(e.v->>'name'))) end) $$;
-- the same answer for Tim, to go through with them in the room (null: no timeline), and under "tim" what only his own page says: what is held
-- back from them and why, and whether the calendar link changed when someone was taken off
create function public.agent_campaign_show(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines; bf boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then return null; end if;
  bf := public.campaign_buyers_before(t);
  return public.campaign_seller_view(t) || jsonb_build_object('tim', jsonb_build_object('buyers_before', bf, 'buyers_ok', t.campaign_buyers_ok_at is not null,
    'shots_held', case when bf then (select jsonb_array_length(b.shots) from public.buyer_plans b where b.property_id = t.property_id) else 0 end,
    'extras_held', public.campaign_extras_held(t.campaign_package),
    'link_off_at', (select k.off_at from public.campaign_calendars k where k.timeline_id = t.id)));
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
revoke all on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_part_undo(uuid, uuid), public.agent_campaign_package(uuid, jsonb, jsonb), public.agent_campaign_share(uuid, boolean),
  public.agent_campaign_calendar_new(uuid), public.agent_campaign_calendar_told(uuid), public.agent_campaign_buyers_ok(uuid, boolean),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) from public, anon;
grant execute on function public.agent_timeline_template_part(text, text), public.agent_campaign_part(uuid, text, text), public.agent_campaign_part_undo(uuid, uuid), public.agent_campaign_package(uuid, jsonb, jsonb), public.agent_campaign_share(uuid, boolean),
  public.agent_campaign_calendar_new(uuid), public.agent_campaign_calendar_told(uuid), public.agent_campaign_buyers_ok(uuid, boolean),
  public.agent_campaign_show(uuid), public.vendor_campaign_read(uuid) to authenticated;
revoke all on function public.campaign_seller_view(public.property_timelines), public.campaign_buyers_before(public.property_timelines), public.campaign_extra_priced(text), public.campaign_extras_held(jsonb), public.campaign_person_off(), public.campaign_same_or_slip(text, text), public.campaign_same_owner(text, text),
  public.timeline_segment_steps(public.property_timelines, public.timeline_templates, text, text, boolean), public.timeline_round_open(public.property_timelines, public.timeline_templates),
  public.timeline_on_market(uuid, int), public.timeline_round_moved(), public.timeline_round_dates(), public.timeline_round_day(), public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) from public, anon, authenticated;
grant execute on function public.appraisal_changes_claim(uuid, text), public.campaign_calendar_read(text) to service_role;
