-- 133: insulation, heating and windows, each its own answer on an agreement (Tim, 1 January 2027, 1:33pm: "it is very important in Dunedin to ensure these are
-- parsed out and well described", 1:37pm, and "Build both", 2:59pm).
--
--   * Five new answers, kept as plain words beside the others: hCeil, hUnder, hWalls, hHeat, hWin. onboarding/src/warm-core.js says how each is written. They are facts
--     about the home like any other, so they go on its property file and into the next draft as the others do. The older box, pHeat, stays as "Anything else?".
--   * agreements.home_questions: whether an agreement is asked them. Every agreement already sent or signed: no, so nothing about it changes and it can be signed as it is.
--     A new one, and a draft nobody has been sent: yes. The page asks for an answer to each before anyone signs ("Not sure" is an answer).
--   * A First visit's taps fill in what they can of the five (fv_warm, the same rules as warm-core.js: tests/warm-local.js), in place of the one line they used to make.
--     Worked out when a room or a tap is next saved on a visit: nothing already on a file is changed here.
--   * The property export's "heating" says all of it.
-- Additive: one column. No agreement's terms, answers or signatures are touched. The older page goes on as it did, and never looks at any of this.
-- Undo: 133_heating_questions_undo.sql.

set local lock_timeout = '5s';

alter table public.agreements add column home_questions boolean not null default false;
comment on column public.agreements.home_questions is 'Asked the insulation, heating and windows questions, and each needs an answer before anyone signs (133)';
alter table public.agreements alter column home_questions set default true;
update public.agreements a set home_questions = true
 where a.status = 'draft' and a.sent_at is null and a.signed_at is null and not exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null);

create function public.warm_keys() returns text[] language sql immutable set search_path = public as $$ select array['hCeil', 'hUnder', 'hWalls', 'hHeat', 'hWin'] $$;
create or replace function public.desc_keys() returns text[] language sql immutable as $$ select array['pType','pYear','pBed','pBath','pFloor','pLand','pBuild','pPark','hCeil','hUnder','hWalls','hHeat','hWin','pHeat','pLove','chattels','chatOther'] $$;
insert into public.profile_keys (key, label, grp, position, vendor, ql_column)
  select k.key, k.label, h.grp, k.position, h.vendor, null from public.profile_keys h, (values ('hCeil', 'Ceiling insulation', 85), ('hUnder', 'Underfloor insulation', 86), ('hWalls', 'Wall insulation', 87), ('hHeat', 'Heating', 88), ('hWin', 'Windows', 89)) k(key, label, position)
   where h.key = 'pHeat'
  on conflict (key) do update set label = excluded.label, grp = excluded.grp, position = excluded.position, vendor = excluded.vendor;   -- put back on after its undo
update public.profile_keys set label = 'Heating and insulation notes' where key = 'pHeat';

-- a fact on the home's file goes onto a draft as it did, but never one of the five onto a draft that isn't asked them: that one keeps its one box
CREATE OR REPLACE FUNCTION public.profile_sync_draft(p_property uuid, p_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare f public.property_fact_values; ag public.agreements;
begin
  if coalesce(current_setting('app.profile_backfill', true), '') = 'on' or not (p_key = any (public.desc_keys())) then return; end if;
  select v.* into f from public.property_profile c join public.property_fact_values v on v.id = c.value_id where c.property_id = p_property and c.key = p_key;
  if f.id is null or f.value is null then return; end if;
  for ag in select * from public.agreements a where a.property_id = p_property and a.status = 'draft' and a.signed_at is null
              and (a.home_questions or not (p_key = any (public.warm_keys())))
              and not exists (select 1 from public.agreement_people x where x.agreement_id = a.id and x.signed_at is not null) loop
    if (ag.answers ->> p_key) is not distinct from (f.value #>> '{}') then continue; end if;
    begin
      update public.agreements set answers = coalesce(answers, '{}'::jsonb) || jsonb_build_object(p_key, case when jsonb_typeof(f.value) in ('string', 'array') then f.value else to_jsonb(f.value #>> '{}') end)
       where id = ag.id and status = 'draft';
    exception when others then perform public.shared_note('profile_sync_draft', jsonb_build_object('agreement', ag.id, 'key', p_key, 'error', sqlerrm)); end;
  end loop;
end $function$;

-- all of it on one line, for the property export
create function public.warm_line(d jsonb) returns jsonb language sql immutable set search_path = public as $$
  select case when x.t is null then d -> 'pHeat' else to_jsonb(x.t || coalesce('. ' || nullif(btrim(d ->> 'pHeat'), ''), '')) end
    from (select string_agg(k.label || ': ' || (d ->> k.key), '. ' order by k.o) t
            from (values (1, 'hCeil', 'Ceiling insulation'), (2, 'hUnder', 'Underfloor insulation'), (3, 'hWalls', 'Wall insulation'), (4, 'hHeat', 'Heating'), (5, 'hWin', 'Windows')) k(o, key, label)
           where btrim(coalesce(d ->> k.key, '')) <> '') x $$;

-- what a First visit's taps say of the five. rooms: [{ base, label, features }] in their order; the two lists in lower case, as fv_list gives them. What a tap can't
-- say (one "Partial" for several places, "None seen", "Unknown") is left for the owner
create function public.fv_warm(p_rooms jsonb, p_ins text[], p_glz text[]) returns jsonb language plpgsql immutable set search_path = public as $$
declare o jsonb := '{}'; spots text[]; part boolean := 'partial' = any (p_ins); h record; l text[]; heat text[] := '{}'; g text[]; a text; n int;
        known constant text[] := array['Lounge', 'Dining', 'Kitchen', 'Hallway', 'Main bedroom', 'Other bedrooms', 'Bathroom', 'Whole home'];
begin
  spots := array(select x from unnest(array['ceiling', 'underfloor', 'walls']) x where x = any (p_ins));
  if not ('none seen' = any (p_ins)) and not (part and cardinality(spots) > 1) then
    foreach a in array spots loop o := o || jsonb_build_object(case a when 'ceiling' then 'hCeil' when 'underfloor' then 'hUnder' else 'hWalls' end, case when part then 'Partly' else 'Yes' end); end loop;
  end if;
  for h in select * from (values (1, 'Heat pump', 'Heat pump'), (2, 'Woodburner', 'Wood burner'), (3, 'Panel heater', 'Panel heater'), (4, 'Underfloor heating', 'Underfloor heating'), (5, 'Ventilation', 'Ventilation system'), (6, 'Fireplace', 'Other: Fireplace')) t(o, tap, says) order by t.o loop
    select count(*), array_agg(x.nm order by x.k nulls last, x.at) filter (where x.nm <> '') into n, l from (
      select y.nm, min(y.at) at, array_position(known, y.nm) k from (
        select e.at, coalesce((select w from unnest(known) w where lower(w) = lower(z.nm)), z.nm) nm
          from jsonb_array_elements(p_rooms) with ordinality e(r, at)
         cross join lateral (select case when e.r ->> 'label' ~* 'master|main bed' then 'Main bedroom' else coalesce('{"living": "Lounge", "open_plan": "Open plan living", "lounge": "Lounge", "dining": "Dining", "kitchen": "Kitchen", "hallway": "Hallway", "bedroom": "Other bedrooms", "bathroom": "Bathroom"}'::jsonb ->> (e.r ->> 'base'),
           btrim(left(btrim(regexp_replace(translate(coalesce(e.r ->> 'label', ''), '();,·“”', '     ""'), '\s+', ' ', 'g')), 40))) end nm) z
         where jsonb_typeof(e.r -> 'features') = 'array' and e.r -> 'features' ? h.tap) y group by y.nm) x;
    if n > 0 then heat := heat || (h.says || coalesce(' (' || (select string_agg(case when r ~ '^[A-Z]{2}' then r else lower(left(r, 1)) || substr(r, 2) end, ', ' order by i) from unnest(l) with ordinality q(r, i)) || ')', '')); end if;
  end loop;
  if cardinality(heat) > 0 then o := o || jsonb_build_object('hHeat', array_to_string(heat, ' · ')); end if;
  g := array(select x from unnest(array['triple', 'double', 'single']) x where x = any (p_glz) or (x = 'double' and 'retrofit double' = any (p_glz)));
  a := case when 'mixed' = any (p_glz) or cardinality(g) > 1 then 'A mix' || case when cardinality(g) > 0 then ': ' || array_to_string(g, ', ') else '' end when cardinality(g) = 1 then initcap(g[1]) end;
  if a is not null then o := o || jsonb_build_object('hWin', a || case when 'retrofit double' = any (p_glz) then '; fitted into the older frames' else '' end || case when 'thermal break' = any (p_glz) then '; frames: thermally broken aluminium' else '' end); end if;
  return o;
end $$;

create or replace function public.fv_composed_keys() returns text[] language sql immutable as $$ select array['pBuild', 'pPark', 'pHeat'] || public.warm_keys() $$;
create or replace function public.fv_compose(p_property uuid, p_visit uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cl text[]; rf text[]; g int; ps int; b text; pk text; f text; rooms jsonb; w jsonb;
begin
  -- Construction
  cl := public.fv_list(p_property, 'cladding'); rf := public.fv_list(p_property, 'roofing');
  b := concat_ws('; ', public.fv_and(cl), case when array_length(rf, 1) > 0 then public.fv_and(rf) || ' roof' end);
  perform public.fv_derive(p_property, 'pBuild', to_jsonb(public.fv_cap(nullif(b, ''))), p_visit, 'First visit: from your taps', false);
  -- Parking
  g := public.fv_num(p_property, 'garaging'); ps := public.fv_num(p_property, 'parking_spaces');
  pk := concat_ws(', ', case when g = 1 then 'single garage' when g = 2 then 'double garage' when g > 2 then g || '-car garage' end,
                        case when ps = 1 then '1 off-street park' when ps > 1 then ps || ' off-street parks' end);
  perform public.fv_derive(p_property, 'pPark', to_jsonb(public.fv_cap(nullif(pk, ''))), p_visit, 'First visit: from your taps', false);
  -- Insulation, heating and windows (133): each its own answer, as the agreement asks it. The one line these used to make goes, where it was this visit's own
  select coalesce(jsonb_agg(jsonb_build_object('base', r.base, 'label', r.label, 'features', r.features) order by r.position, r.created_at, r.id), '[]'::jsonb) into rooms
    from public.property_rooms r where r.property_id = p_property and r.archived_at is null;
  w := public.fv_warm(rooms, public.fv_list(p_property, 'insulation'), public.fv_list(p_property, 'glazing'));
  foreach f in array public.warm_keys() loop perform public.fv_derive(p_property, f, w -> f, p_visit, 'First visit: from your taps', false); end loop;
  perform public.fv_derive(p_property, 'pHeat', null, p_visit, 'First visit: from your taps', false);
end $$;

-- as 016, but for "heating"
CREATE OR REPLACE FUNCTION public.agent_property_export(p_property uuid, p_details boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare p record; d jsonb; s jsonb; land numeric; items jsonb; recs jsonb; prov jsonb; lo jsonb; out jsonb; withheld jsonb := '[]'::jsonb; dk text;
  dmap jsonb := '{"workDetail":"work_detail","wtDetail":"weathertightness_detail","methDetail":"meth_detail","defDetail":"defects_detail","hazOther":"hazards_other"}';
begin
  if not public.is_agent() then raise exception 'Only Tim can export a property file'; end if;
  select * into p from public.properties where id = p_property;
  if p.id is null then raise exception 'Property not found'; end if;
  d := coalesce(p.description, '{}'::jsonb); s := coalesce(p.disclosures, '{}'::jsonb);
  if not coalesce(p_details, false) then
    for dk in select jsonb_object_keys(dmap) loop
      if coalesce(trim(s->>dk), '') <> '' then withheld := withheld || to_jsonb('disclosures.' || (dmap->>dk)); end if;
      s := s - dk;
    end loop;
    select coalesce(jsonb_agg(x order by x), '[]'::jsonb) into withheld from jsonb_array_elements_text(withheld) x;
  end if;
  land := case when coalesce(d->>'pLand', '') ~ '^\s*\d+(\.\d+)?\s*(m2|m²|sqm|square metres)?\s*$' then substring(d->>'pLand' from '\d+(?:\.\d+)?')::numeric end;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', e.key, 'label', e.value->'label', 'value', e.value->'value', 'display', e.value->'display',
      'note', e.value->'note', 'source', e.value->'source', 'source_name', e.value->'source_name', 'source_url', e.value->'source_url',
      'as_of', e.value->'as_of', 'as_of_label', e.value->'as_of_label', 'fetched_at', e.value->'fetched_at')) order by e.key), '[]'::jsonb)
    into recs from jsonb_each(case when jsonb_typeof(p.found) = 'object' then p.found else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'object';
  select coalesce(jsonb_object_agg(e.key, jsonb_strip_nulls(jsonb_build_object('from', e.value->'from', 'source', e.value->'source', 'source_name', e.value->'source_name',
      'as_of', e.value->'as_of', 'as_of_label', e.value->'as_of_label'))), '{}'::jsonb)
    into prov from jsonb_each(case when jsonb_typeof(p.provenance) = 'object' then p.provenance else '{}'::jsonb end) e where jsonb_typeof(e.value) = 'object';
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', x.id, 'kind', x.kind, 'folder', x.folder, 'title', coalesce(x.title, x.name), 'file_name', x.name,
      'date', to_char(coalesce(x.issued_on, (x.taken_at at time zone 'Pacific/Auckland')::date, (x.created_at at time zone 'Pacific/Auckland')::date), 'YYYY-MM-DD'),
      'issued_on', to_char(x.issued_on, 'YYYY-MM-DD'), 'taken_at', x.taken_at, 'added_at', x.created_at, 'size_bytes', x.size_bytes, 'sha256', x.sha256,
      'mime_type', x.mime_type, 'room', x.room, 'caption', x.caption, 'width', x.width, 'height', x.height, 'origin', x.source,
      'shared_with_vendors', x.shared_at is not null)) order by k.position, x.created_at), '[]'::jsonb)
    into items from public.property_documents x join public.repo_kinds k on k.kind = x.kind
    where x.property_id = p_property and x.archived_at is null and x.source <> 'generated' and k.exportable and x.sha256 is not null and x.size_bytes is not null and x.mime_type is not null;
  select jsonb_build_object(
      'agency_papers', count(*) filter (where x.archived_at is null and (x.source = 'generated' or k.folder = 'agency')),
      'removed', count(*) filter (where x.archived_at is not null),
      'not_sorted', count(*) filter (where x.archived_at is null and x.source <> 'generated' and k.kind is null),
      'missing_details', count(*) filter (where x.archived_at is null and x.source <> 'generated' and k.exportable and (x.sha256 is null or x.size_bytes is null or x.mime_type is null)),
      'withheld', withheld)
    into lo from public.property_documents x left join public.repo_kinds k on k.kind = x.kind where x.property_id = p_property;
  out := jsonb_build_object(
    'schema', 'mre.property/1',
    'exported_at', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'source', jsonb_build_object('system', 'dunnerstunner onboarding', 'agency', 'McGuire Real Estate Limited'),
    'property', jsonb_strip_nulls(jsonb_build_object('ref', p.id, 'address', p.address, 'title_ref', nullif(p.title_ref, ''), 'legal_description', nullif(p.legal_description, ''),
      'land_area_m2', land,
      'description', jsonb_strip_nulls(jsonb_build_object('type', d->'pType', 'year_built', d->'pYear', 'bedrooms', d->'pBed', 'bathrooms', d->'pBath', 'floor_area', d->'pFloor',
        'land_area', d->'pLand', 'construction', d->'pBuild', 'parking', d->'pPark', 'heating', public.warm_line(d), 'chattels', d->'chattels', 'other_chattels', d->'chatOther')),
      'disclosures', jsonb_strip_nulls(jsonb_build_object('work', s->'work', 'work_detail', s->'workDetail', 'weathertightness', s->'wt', 'weathertightness_detail', s->'wtDetail',
        'meth', s->'meth', 'meth_detail', s->'methDetail', 'defects', s->'def', 'defects_detail', s->'defDetail', 'hazards', s->'hazards', 'hazards_other', s->'hazOther')),
      'provenance', prov)),
    'public_records', recs,
    'items', items,
    'left_out', lo);
  insert into public.property_document_events (property_id, actor, kind, detail)
  values (p_property, coalesce(auth.jwt()->>'email', 'agent'), 'exported', jsonb_build_object('schema', 'mre.property/1', 'items', jsonb_array_length(items), 'public_records', jsonb_array_length(recs), 'details', coalesce(p_details, false)));
  return out;
end $function$;

revoke execute on function public.warm_keys(), public.warm_line(jsonb), public.fv_warm(jsonb, text[], text[]) from public, anon, authenticated;
