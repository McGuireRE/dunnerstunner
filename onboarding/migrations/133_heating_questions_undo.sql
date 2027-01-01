-- Takes 133 off again. Put the older page and the older PDF function back first. An agreement answered with the five questions keeps its answers, and so does a signed one: the older page and PDF
-- only don't show them. So if any agreement has been SIGNED with them, don't put the older PDF back: leave that as it is. Any fact kept on a property file by then stays there too, unlisted.
set local lock_timeout = '5s';
create or replace function public.fv_compose(p_property uuid, p_visit uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cl text[]; rf text[]; ins text[]; gl text[]; heat text[] := '{}'; g int; ps int; b text; pk text; h text; n int; f text; parts text[];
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
  -- Heating and insulation
  foreach f in array array['Heat pump', 'Woodburner', 'Fireplace', 'Panel heater', 'Underfloor heating'] loop
    select count(*) into n from public.property_rooms where property_id = p_property and archived_at is null and features ? f;
    if n = 1 or (n > 1 and f = 'Underfloor heating') then heat := heat || lower(f); elsif n > 1 then heat := heat || (n || ' ' || lower(f) || 's'); end if;
  end loop;
  ins := public.fv_list(p_property, 'insulation'); gl := public.fv_list(p_property, 'glazing');
  parts := array_remove(array[
    public.fv_and(heat),
    case when 'none seen' = any (ins) then 'no insulation seen'
         when array(select x from unnest(ins) x where x in ('ceiling', 'underfloor', 'walls')) <> '{}'
           then public.fv_and(array(select case x when 'walls' then 'wall' else x end from unnest(ins) x where x in ('ceiling', 'underfloor', 'walls'))) || ' insulation'
         when 'partial' = any (ins) then 'partial insulation' end,
    case when array_length(gl, 1) > 0 then public.fv_and(gl) || ' glazing' end], null);
  h := array_to_string(parts, '; ');
  perform public.fv_derive(p_property, 'pHeat', to_jsonb(public.fv_cap(nullif(h, ''))), p_visit, 'First visit: from your taps', false);
end $$;
create or replace function public.fv_composed_keys() returns text[] language sql immutable as $$ select array['pBuild', 'pPark', 'pHeat'] $$;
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
        'land_area', d->'pLand', 'construction', d->'pBuild', 'parking', d->'pPark', 'heating', d->'pHeat', 'chattels', d->'chattels', 'other_chattels', d->'chatOther')),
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
              and not exists (select 1 from public.agreement_people x where x.agreement_id = a.id and x.signed_at is not null) loop
    if (ag.answers ->> p_key) is not distinct from (f.value #>> '{}') then continue; end if;
    begin
      update public.agreements set answers = coalesce(answers, '{}'::jsonb) || jsonb_build_object(p_key, case when jsonb_typeof(f.value) in ('string', 'array') then f.value else to_jsonb(f.value #>> '{}') end)
       where id = ag.id and status = 'draft';
    exception when others then perform public.shared_note('profile_sync_draft', jsonb_build_object('agreement', ag.id, 'key', p_key, 'error', sqlerrm)); end;
  end loop;
end $function$;
create or replace function public.desc_keys() returns text[] language sql immutable as $$ select array['pType','pYear','pBed','pBath','pFloor','pLand','pBuild','pPark','pHeat','pLove','chattels','chatOther'] $$;
update public.profile_keys set label = 'Heating' where key = 'pHeat';
drop function public.fv_warm(jsonb, text[], text[]);
drop function public.warm_line(jsonb);
drop function public.warm_keys();
delete from public.profile_keys k where k.key in ('hCeil', 'hUnder', 'hWalls', 'hHeat', 'hWin') and not exists (select 1 from public.property_fact_values v where v.key = k.key);
alter table public.agreements drop column home_questions;
