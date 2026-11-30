-- 042: living areas (Tim, 30 November 2026, high priority: "the properties are being compared on bathrooms, and little else. I would like
-- to have bedrooms and living spaces included, at minimum"). Builds on 034 to 041. Additive only: one new nullable column, one new
-- internal helper, and four functions replaced with only what must change. No existing row, policy, trigger or signed-record protection
-- is changed, and a copy already sealed never changes (its content is frozen; appraisal_seal_of reads only what was sealed).
--
--   appraisal_comps.living_areas   smallint, 0 to 9, null when not known. Tim types it on the comparable editor (the table's own
--                      Row Level Security and guard_appraisal_comp apply, as for every other figure).
--   appraisal_pack_int(v, lo, hi, what)  internal: a whole number from a pack, or null; a fraction or a number outside lo to hi is refused
--                      (so the comparable is skipped with the reason, as appraisal_pack_num does for the others).
--   agent_comps_import  (034) replaced with only living_areas added: read from a pack (mre.comps/1), a blank never clears what Tim typed.
--   agent_appraisal_new_version  (037) replaced with only living_areas added to the comparables it copies into the updated version.
--   appraisal_snapshot_build  (041's text) replaced with only 'living_areas' added to each sealed comparable.
--   ap_subject  (037) replaced with only 'living_areas' added to the keys of the vendor's own figures it keeps.
--
-- The subject property's living areas are not a new column: the property record already holds them, once, as the profile fact
-- living_dining ("Living and dining areas", a count on the property profile since 031), with every source and Tim's choice. The portal
-- reads that fact for the "Yours" column (APPR.subjectOf), as it reads bathrooms (pBath), so the figure is entered once and used
-- everywhere. Bedrooms for "Yours" come from Tim's room calls, else the profile's chosen pBed (only ever Tim's own entry, 028).

alter table public.appraisal_comps add column living_areas smallint constraint appraisal_comps_living_areas_check check (living_areas between 0 and 9);
comment on column public.appraisal_comps.living_areas is 'Living areas (lounge, family, separate dining), 0 to 9; null when not known.';

-- a whole number from a pack: null when absent or blank; refused when it is not a whole number or is outside lo to hi
create or replace function public.appraisal_pack_int(v jsonb, lo numeric, hi numeric, what text) returns numeric
language plpgsql immutable set search_path = public as $$
declare n numeric;
begin
  n := public.appraisal_pack_num(v, lo, hi, what);
  if n is not null and n <> trunc(n) then raise exception '% must be a whole number', what; end if;
  return n;
end $$;
revoke all on function public.appraisal_pack_int(jsonb, numeric, numeric, text) from public, anon, authenticated;

-- the vendor's own figures for the "Yours" column (037's ap_subject, with only living_areas added to the keys it keeps)
create or replace function public.ap_subject(p jsonb, p_cv boolean) returns jsonb
language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end) as e(k, v)
   where k in ('bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'year_built', 'garaging', 'parking', 'cv') and (k <> 'cv' or coalesce(p_cv, false))
     and ((jsonb_typeof(v) = 'number' and (v #>> '{}')::numeric >= 0 and (v #>> '{}')::numeric < 10000000000)
       or (jsonb_typeof(v) = 'string' and length(v #>> '{}') between 1 and 120 and not public.appraisal_contact_problem(v #>> '{}')))
$$;
revoke all on function public.ap_subject(jsonb, boolean) from public, anon, authenticated;

-- ═══════════════ importing a comparables pack (034's text, with only living_areas added) ═══════════════
create or replace function public.agent_comps_import(p_appraisal uuid, p_pack jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; c jsonb; i int := 0; ex public.appraisal_comps; found_ex boolean;
  added int := 0; updated int := 0; kept int := 0; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb; nextpos int;
  d_src text; d_at timestamptz; src text; ref text; addr text; st text; ctext text; hints jsonb; h jsonb; prob text; x record;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if p_pack is null or jsonb_typeof(p_pack) <> 'object' or p_pack->>'format' is distinct from 'mre.comps/1' then
    raise exception 'That isn''t a comparables pack (format mre.comps/1)';
  end if;
  if length(p_pack::text) > 1000000 then raise exception 'That pack is too big to import at once'; end if;
  if jsonb_typeof(p_pack->'comps') is distinct from 'array' then raise exception 'The pack has no list of comparables'; end if;
  if jsonb_array_length(p_pack->'comps') > 60 then raise exception 'At most 60 comparables in one pack'; end if;
  d_src := coalesce(lower(public.appraisal_pack_text(p_pack->'source', 20)), 'reinz');
  if d_src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'Unknown source %', d_src; end if;
  d_at := coalesce(public.appraisal_pack_ts(p_pack->'gathered_at'), now());
  select coalesce(max(position), 0) into nextpos from public.appraisal_comps where appraisal_id = p_appraisal;
  for c in select value from jsonb_array_elements(p_pack->'comps') loop
    i := i + 1;
    begin
      if jsonb_typeof(c) <> 'object' then raise exception 'not a comparable'; end if;
      addr := regexp_replace(coalesce(public.appraisal_pack_text(c->'address', 400), ''), '\s+', ' ', 'g');
      if length(addr) < 3 then raise exception 'no address'; end if;
      if length(addr) > 300 then raise exception 'the address is too long'; end if;
      st := coalesce(lower(public.appraisal_pack_text(c->'status', 20)), 'sold');
      if st not in ('sold', 'listed', 'context') then raise exception 'status must be sold, listed or context'; end if;
      src := coalesce(lower(public.appraisal_pack_text(c->'source', 20)), d_src);
      if src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'unknown source %', src; end if;
      ref := public.appraisal_pack_text(c->'ref', 200);
      if c ? 'ring' and public.appraisal_pack_text(c->'ring', 20) is not null and public.appraisal_pack_text(c->'ring', 20) not in ('suburb', '750m', '1500m', 'further') then
        raise exception 'ring must be suburb, 750m, 1500m or further';
      end if;
      -- the cleaned values, all at once (a wrong one skips this comparable)
      select public.appraisal_pack_text(c->'suburb', 100) as suburb,
        public.appraisal_pack_num(c->'price', 1, 999999999, 'price')::integer as price,
        public.appraisal_pack_date(c->'sold_on', 'sold_on') as sold_on, public.appraisal_pack_date(c->'listed_on', 'listed_on') as listed_on,
        public.appraisal_pack_text(c->'method', 100) as method, public.appraisal_pack_num(c->'days_to_sell', 0, 3650, 'days_to_sell')::integer as days_to_sell,
        public.appraisal_pack_num(c->'bedrooms', 0, 50, 'bedrooms')::integer as bedrooms, round(public.appraisal_pack_num(c->'bathrooms', 0, 50, 'bathrooms'), 1) as bathrooms,
        public.appraisal_pack_int(c->'living_areas', 0, 9, 'living_areas')::smallint as living_areas,
        round(public.appraisal_pack_num(c->'floor_m2', 0.1, 99999, 'floor_m2'), 1) as floor_m2, round(public.appraisal_pack_num(c->'land_m2', 0.1, 99999999, 'land_m2'), 1) as land_m2,
        public.appraisal_pack_num(c->'cv', 1, 999999999, 'cv')::integer as cv, public.appraisal_pack_text(c->'agency', 150) as agency,
        (lower(coalesce(c->>'sold_by_tim', '')) = 'true') as sold_by_tim, public.appraisal_pack_text(c->'ad_text', 8000) as ad_text,
        public.appraisal_pack_text(c->'ring', 20) as ring, public.appraisal_pack_num(c->'distance_m', 0, 1000000, 'distance_m')::integer as distance_m,
        public.appraisal_pack_url(c->'url') as url, coalesce(public.appraisal_pack_ts(c->'gathered_at'), d_at) as gathered_at
        into x;
      ctext := public.appraisal_pack_text(c->'compare_text', 4000);
      if ctext is not null then
        prob := public.appraisal_wording_problem(to_jsonb(ctext));
        if prob <> '' then notes := notes || jsonb_build_object('n', i, 'note', 'How it compares was left out: ' || prob); ctext := null; end if;
      end if;
      if x.method is not null and public.appraisal_wording_problem(to_jsonb(x.method)) <> '' then
        notes := notes || jsonb_build_object('n', i, 'note', 'The method was left out: ' || public.appraisal_wording_problem(to_jsonb(x.method))); x.method := null;
      end if;
      hints := '[]'::jsonb;
      if jsonb_typeof(c->'photos') = 'array' then
        for h in select value from jsonb_array_elements(c->'photos') limit 30 loop
          if jsonb_typeof(h) = 'object' and (public.appraisal_pack_text(h->'file', 200) is not null or public.appraisal_pack_url(h->'url') is not null) then
            hints := hints || jsonb_strip_nulls(jsonb_build_object('file', nullif(regexp_replace(coalesce(public.appraisal_pack_text(h->'file', 200), ''), '^.*[/\\]', ''), ''), 'url', public.appraisal_pack_url(h->'url')));
          end if;
        end loop;
      end if;
      -- the match: by source and reference, else by address
      found_ex := false;
      if ref is not null then
        select * into ex from public.appraisal_comps where appraisal_id = p_appraisal and source = src and source_ref = ref;
        found_ex := found;
      end if;
      if not found_ex then
        select * into ex from public.appraisal_comps where appraisal_id = p_appraisal and (source_ref is null or ref is null)
          and (lower(regexp_replace(address, '\s+', ' ', 'g')) = lower(addr) or public.appraisal_addr_same(address, addr)) order by position limit 1;
        found_ex := found;
      end if;
      if found_ex then
        if ex.compare_ticked and ctext is not null and ctext is distinct from ex.compare_text then kept := kept + 1; end if;
        update public.appraisal_comps set
          status = case when ex.status = 'context' then 'context' else st end,
          suburb = coalesce(x.suburb, suburb), price = coalesce(x.price, price), sold_on = coalesce(x.sold_on, sold_on), listed_on = coalesce(x.listed_on, listed_on),
          method = coalesce(x.method, method), days_to_sell = coalesce(x.days_to_sell, days_to_sell), bedrooms = coalesce(x.bedrooms, bedrooms), living_areas = coalesce(x.living_areas, living_areas),
          bathrooms = coalesce(x.bathrooms, bathrooms), floor_m2 = coalesce(x.floor_m2, floor_m2), land_m2 = coalesce(x.land_m2, land_m2), cv = coalesce(x.cv, cv),
          agency = coalesce(x.agency, agency), sold_by_tim = sold_by_tim or x.sold_by_tim, ad_text = coalesce(x.ad_text, ad_text),
          compare_text = case when compare_ticked or ctext is null then compare_text else ctext end,
          ring = coalesce(x.ring, ring), distance_m = coalesce(x.distance_m, distance_m),
          source = src, source_ref = coalesce(ref, source_ref), source_url = coalesce(x.url, source_url), gathered_at = x.gathered_at,
          photo_hints = (select coalesce(jsonb_agg(distinct e), '[]'::jsonb) from jsonb_array_elements(photo_hints || hints) e)
          where id = ex.id;
        updated := updated + 1;
      else
        nextpos := nextpos + 1;
        insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, listed_on, method, days_to_sell, bedrooms, bathrooms, living_areas,
            floor_m2, land_m2, cv, agency, sold_by_tim, ad_text, compare_text, compare_ticked, ring, distance_m, source, source_ref, source_url, gathered_at, photo_hints)
          values (p_appraisal, nextpos, st, addr, coalesce(x.suburb, ''), x.price, x.sold_on, x.listed_on, coalesce(x.method, ''), x.days_to_sell, x.bedrooms, x.bathrooms, x.living_areas,
            x.floor_m2, x.land_m2, x.cv, coalesce(x.agency, ''), x.sold_by_tim, coalesce(x.ad_text, ''), coalesce(ctext, ''), false, x.ring, x.distance_m, src, ref, x.url, x.gathered_at, hints);
        added := added + 1;
      end if;
    exception when others then
      skipped := skipped || jsonb_build_object('n', i, 'why', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('added', added, 'updated', updated, 'kept_ticked', kept, 'skipped', skipped, 'notes', notes);
end $$;
revoke all on function public.agent_comps_import(uuid, jsonb) from public, anon;
grant execute on function public.agent_comps_import(uuid, jsonb) to authenticated;

-- ═══════════════ "Make an updated version" (037's text, with only living_areas added to the comparables copied) ═══════════════
create or replace function public.agent_appraisal_new_version(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; chain uuid; newest uuid; nid uuid; ex uuid; c record; cid uuid; cmap jsonb := '[]'::jsonb; media jsonb; assets jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status <> 'sent' then raise exception 'Only a sent appraisal is updated this way. This one can still be changed as it is'; end if;
  chain := public.appraisal_chain_of(r.id);
  perform 1 from public.appraisal_views where id = chain for update;   -- one update at a time per chain
  select appraisal_id into newest from public.appraisal_snapshots where chain_id = chain order by version desc limit 1;
  if newest is distinct from r.id then raise exception 'There is a newer version of this appraisal. Update that one'; end if;
  select v.appraisal_id into ex from public.appraisal_versions v join public.appraisal_views a on a.id = v.appraisal_id
   where v.chain_id = chain and a.status <> 'sent' order by v.made_at desc limit 1;
  if ex is not null then return jsonb_build_object('appraisal_id', ex, 'existing', true, 'comps', '[]'::jsonb, 'media', '[]'::jsonb, 'assets', '[]'::jsonb); end if;
  -- the draft never names the sent version's header or video files: they come back as its own once copied (setup.copyPending lists
  -- what is still to copy, so the portal can finish later, and warns before sending while anything is left)
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, sections, fields, setup, kind, private_notes)
    values (r.property_id, r.title, r.address, r.prepared_for, 'draft',
      (select coalesce(jsonb_agg(s order by i), '[]'::jsonb) from jsonb_array_elements(r.sections) with ordinality as e(s, i)
        where not (s->>'type' = 'intro' or (s->>'type' = 'header' and s->>'src' = 'asset'))),
      r.fields,
      (case when jsonb_typeof(r.setup->'headerOpt') = 'object' then jsonb_set(r.setup, '{headerOpt}', (r.setup->'headerOpt') - 'asset') else r.setup end) - 'intro' - 'copyPending'
        || jsonb_build_object('copyPending', jsonb_build_object(
             'media', '[]'::jsonb,
             'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'role', a.role) order by a.created_at), '[]'::jsonb)
                          from public.appraisal_assets a where a.appraisal_id = r.id
                           and ((a.role = 'header' and r.setup->'headerOpt'->>'asset' = a.id::text) or (a.role = 'intro' and r.setup->'intro'->>'asset' = a.id::text))),
             'intro', r.setup->'intro')),
      r.kind, r.private_notes) returning id into nid;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id) values (nid, r.id, chain);
  for c in select * from public.appraisal_comps where appraisal_id = r.id order by position, created_at, id loop
    insert into public.appraisal_comps (appraisal_id, position, shown, status, address, suburb, price, sold_on, listed_on, method, days_to_sell, bedrooms, bathrooms, living_areas,
        floor_m2, land_m2, cv, agency, sold_by_tim, ad_text, compare_text, compare_ticked, private_note, ring, distance_m, source, source_ref, source_url, gathered_at, photo_hints)
      values (nid, c.position, c.shown, c.status, c.address, c.suburb, c.price, c.sold_on, c.listed_on, c.method, c.days_to_sell, c.bedrooms, c.bathrooms, c.living_areas,
        c.floor_m2, c.land_m2, c.cv, c.agency, c.sold_by_tim, c.ad_text, c.compare_text, c.compare_ticked, c.private_note, c.ring, c.distance_m, c.source, c.source_ref, c.source_url, c.gathered_at, c.photo_hints)
      returning id into cid;
    cmap := cmap || jsonb_build_object('from', c.id, 'to', cid);
  end loop;
  -- the photos still to copy, each with the comparable it now belongs to on the draft
  select coalesce(jsonb_agg(jsonb_build_object('from', m.path, 'comp', (select x->>'to' from jsonb_array_elements(cmap) x where x->>'from' = m.comp_id::text)) order by m.position, m.created_at), '[]'::jsonb)
    into media from public.appraisal_media m where m.appraisal_id = r.id and m.comp_id is not null;
  update public.appraisal_views set setup = jsonb_set(setup, '{copyPending,media}', media) where id = nid;
  select setup->'copyPending'->'assets' into assets from public.appraisal_views where id = nid;
  return jsonb_build_object('appraisal_id', nid, 'existing', false, 'comps', cmap, 'media', media, 'assets', assets);
end $$;
revoke all on function public.agent_appraisal_new_version(uuid) from public, anon;
grant execute on function public.agent_appraisal_new_version(uuid) to authenticated;

-- ═══════════════ the sealed copy (041's text, with only living_areas added to each comparable) ═══════════════
create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(s - 'url' - 'asset' - 'photos' - 'clip'), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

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
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role)));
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
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header')));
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;
