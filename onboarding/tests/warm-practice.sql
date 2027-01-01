-- Rollback test for migration 133 (insulation, heating and windows). tests/warm-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes and people only; no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid[]; agent text; owner1 text; pid uuid; p2 uuid := gen_random_uuid(); dr uuid; se uuid; nw uuid; old1 uuid; dsent uuid; fv uuid := gen_random_uuid(); rm uuid := gen_random_uuid(); sigs text; fns text; ags text; files text; facts bigint; snap jsonb; j jsonb; per uuid;
begin
  u := array['00000000-0000-4000-8000-000000001330', '00000000-0000-4000-8000-000000001331']::uuid[];
  insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com');
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u[1], 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; owner1 := jsonb_build_object('sub', u[2], 'email', 'rb-one@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  perform set_config('request.jwt.claims', agent, true);
  -- as it is today: a draft with words typed in the one box, one already sent, and a draft that has been sent before
  insert into public.properties (address) values ('9 Rbwarm Street, Rbvale') returning id into pid;
  insert into public.agreements (ref, property_id, address, status, config, answers) values ('RB-133-DRAFT', pid, '9 Rbwarm Street, Rbvale', 'draft', '{"pct":"2"}', '{"pHeat":"Above and below","pBed":"3"}') returning id into dr;
  insert into public.agreements (ref, address, status, sent_at, legal, config, answers) values ('RB-133-SENT', '11 Rbwarm Street, Rbvale', 'sent', now(), '{"choice":"have"}', '{"pct":"2","ask":"500000","mktMode":"later"}',
    '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"],"pHeat":"Woodburner","_step":9}') returning id into se;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) values (se, 'Robin Rbone', 'rb-one@example.com', 1, u[2]) returning id into per;
  insert into public.agreements (ref, address, status, sent_at, config, answers) values ('RB-133-BACK', '13 Rbwarm Street, Rbvale', 'draft', now(), '{"pct":"2"}', '{}') returning id into dsent;
  select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) into sigs from public.signatures s;
  select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) into fns from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('profile_sync_draft', 'desc_keys', 'fv_composed_keys', 'fv_compose', 'agent_property_export');
  select md5(string_agg((to_jsonb(a) - 'updated_at')::text, ',' order by a.id)) into ags from public.agreements a; select md5(string_agg((to_jsonb(p) - 'updated_at')::text, ',' order by p.id)) into files from public.properties p; select count(*) into facts from public.property_fact_values;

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

create function public.warm_line(d jsonb) returns jsonb language sql immutable set search_path = public as $$
  select case when x.t is null then d -> 'pHeat' else to_jsonb(x.t || coalesce('. ' || nullif(btrim(d ->> 'pHeat'), ''), '')) end
    from (select string_agg(k.label || ': ' || (d ->> k.key), '. ' order by k.o) t
            from (values (1, 'hCeil', 'Ceiling insulation'), (2, 'hUnder', 'Underfloor insulation'), (3, 'hWalls', 'Wall insulation'), (4, 'hHeat', 'Heating'), (5, 'hWin', 'Windows')) k(o, key, label)
           where btrim(coalesce(d ->> k.key, '')) <> '') x $$;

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
  cl := public.fv_list(p_property, 'cladding'); rf := public.fv_list(p_property, 'roofing');
  b := concat_ws('; ', public.fv_and(cl), case when array_length(rf, 1) > 0 then public.fv_and(rf) || ' roof' end);
  perform public.fv_derive(p_property, 'pBuild', to_jsonb(public.fv_cap(nullif(b, ''))), p_visit, 'First visit: from your taps', false);
  g := public.fv_num(p_property, 'garaging'); ps := public.fv_num(p_property, 'parking_spaces');
  pk := concat_ws(', ', case when g = 1 then 'single garage' when g = 2 then 'double garage' when g > 2 then g || '-car garage' end,
                        case when ps = 1 then '1 off-street park' when ps > 1 then ps || ' off-street parks' end);
  perform public.fv_derive(p_property, 'pPark', to_jsonb(public.fv_cap(nullif(pk, ''))), p_visit, 'First visit: from your taps', false);
  select coalesce(jsonb_agg(jsonb_build_object('base', r.base, 'label', r.label, 'features', r.features) order by r.position, r.created_at, r.id), '[]'::jsonb) into rooms
    from public.property_rooms r where r.property_id = p_property and r.archived_at is null;
  w := public.fv_warm(rooms, public.fv_list(p_property, 'insulation'), public.fv_list(p_property, 'glazing'));
  foreach f in array public.warm_keys() loop perform public.fv_derive(p_property, f, w -> f, p_visit, 'First visit: from your taps', false); end loop;
  perform public.fv_derive(p_property, 'pHeat', null, p_visit, 'First visit: from your taps', false);
end $$;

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

  if coalesce(( (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('profile_sync_draft', 'desc_keys', 'fv_composed_keys', 'fv_compose', 'agent_property_export', 'warm_keys', 'warm_line', 'fv_warm')) = fns), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( (select md5(string_agg((to_jsonb(a) - 'updated_at' - 'home_questions')::text, ',' order by a.id)) from public.agreements a) = ags), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement says anything else'); end if;
  if coalesce(( (select md5(string_agg((to_jsonb(p) - 'updated_at')::text, ',' order by p.id)) from public.properties p) = files and (select count(*) from public.property_fact_values) = facts), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no property file does'); end if;
  if coalesce(( (select home_questions and answers->>'pHeat' = 'Above and below' from public.agreements where id = dr)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft nobody has been sent is asked them, and keeps its words'); end if;
  if coalesce(( (select not bool_or(home_questions) from public.agreements where id in (se, dsent))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one already sent is not, nor one sent before'); end if;
  if coalesce(( not exists (select 1 from public.agreements a where a.home_questions and (a.status <> 'draft' or a.sent_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null)))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor anything sent, signed or ended'); end if;
  insert into public.agreements (ref, address, status, config, answers) values ('RB-133-NEW', '15 Rbwarm Street, Rbvale', 'draft', '{}', '{}') returning id into nw; if coalesce(( (select home_questions from public.agreements where id = nw)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new one is'); end if;
  if coalesce(( (select string_agg(key, ',' order by position) = 'pPark,garaging,parking_spaces,hCeil,hUnder,hWalls,hHeat,hWin,pHeat' from public.profile_keys where position between 80 and 90)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same words on its facts'); end if;

  -- the one already sent is signed exactly as it was
  select jsonb_build_object('address', a.address, 'legal_choice', 'have', 'config', a.config, 'answers', a.answers, 'people', '[{"legal_name":"Robin Rbone","email":"rb-one@example.com"}]'::jsonb, 'signer', '{"name":"Robin Rbone"}'::jsonb) into snap from public.agreements a where a.id = se;
  perform set_config('request.jwt.claims', owner1, true); execute 'set local role authenticated'; j := public.vendor_sign(se, 'agreements/' || se || '/signatures/rb1.png', snap, 'RB'); execute 'reset role';
  if coalesce(( (j->>'remaining')::int = 0 and (select status = 'signed' from public.agreements where id = se)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one already sent can still be signed'); end if; perform set_config('request.jwt.claims', agent, true);
  begin execute  format('update public.agreements set answers = answers || ''{"hHeat":"Heat pump"}'' where id = %L', se); bad := bad || E'\n' || upper('and then nothing on it changes') || ' WAS ALLOWED'; exception when others then if position('signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and then nothing on it changes') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- the five, from an agreement to its home's file, and on to the next draft
  update public.agreements set answers = answers || '{"hCeil":"Yes; blanket or segments; about 2016","hUnder":"Concrete floor","hWalls":"Not sure","hHeat":"Heat pump (lounge) · Wood burner (lounge)","hWin":"Double; frames: timber"}' where id = dr;
  if coalesce(( (select description->>'hHeat' = 'Heat pump (lounge) · Wood burner (lounge)' and description->>'hWalls' = 'Not sure' and description->>'pHeat' = 'Above and below' from public.properties where id = pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home''s file has them'); end if;
  if coalesce(( (select count(*) = 5 and bool_and(v.source = 'agreement') from public.property_profile c join public.property_fact_values v on v.id = c.value_id where c.property_id = pid and c.key = any (public.warm_keys()))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('each a fact with where it came from'); end if;
  j := public.agent_property_export(pid, false); if coalesce(( j->'property'->'description'->>'heating' = 'Ceiling insulation: Yes; blanket or segments; about 2016. Underfloor insulation: Concrete floor. Wall insulation: Not sure. Heating: Heat pump (lounge) · Wood burner (lounge). Windows: Double; frames: timber. Above and below'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the export says all of it'); end if;
  if coalesce(( public.warm_line('{"pHeat":"Woodfire"}') = '"Woodfire"' and public.warm_line('{}') is null and public.warm_line('{"hHeat":"Heat pump"}') = '"Heating: Heat pump"'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and only the older words where there are no others'); end if;

  insert into public.agreements (ref, property_id, address, status, sent_at, config, answers, home_questions) values ('RB-133-OLD', pid, '9 Rbwarm Street, Rbvale', 'draft', now(), '{"pct":"2"}', '{"pHeat":"One box"}', false) returning id into old1;
  perform public.agent_profile_set(pid, 'hHeat', '"Pellet fire"'); perform public.agent_profile_set(pid, 'pBed', '"4"');
  perform public.profile_sync_draft(pid, 'hHeat'); perform public.profile_sync_draft(pid, 'pBed');   -- as a First visit, or his choice on the file, does
  if coalesce(( (select answers->>'hHeat' = 'Pellet fire' and answers->>'pBed' = '4' from public.agreements where id = dr)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fact on the file goes onto a draft that is asked'); end if;
  if coalesce(( (select not (answers ?| public.warm_keys()) and answers->>'pBed' = '4' from public.agreements where id = old1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and never one of the five onto one that isn''t'); end if;

  -- a First visit's taps
  perform public.agent_fv_start(fv, p2, '17 Rbwarm Street, Rbvale', 'address', null, now());
  perform public.agent_fv_room(fv, jsonb_build_object('id', rm, 'base', 'living', 'label', 'Living', 'position', 1, 'tim_class', 'living', 'features', '["Heat pump", "Woodburner"]'::jsonb));
  perform public.agent_fv_room(fv, jsonb_build_object('id', gen_random_uuid(), 'base', 'bedroom', 'label', 'Master bedroom', 'position', 2, 'tim_class', 'bedroom', 'features', '["Heat pump"]'::jsonb));
  perform public.agent_fv_fact(fv, 'insulation', '["Ceiling", "Underfloor"]'); perform public.agent_fv_fact(fv, 'glazing', '["Triple", "Double"]');
  if coalesce(( (select description->>'hHeat' = 'Heat pump (lounge, main bedroom) · Wood burner (lounge)' and description->>'hCeil' = 'Yes' and description->>'hUnder' = 'Yes' and description->'hWalls' is null and description->>'hWin' = 'A mix: triple, double' and description->'pHeat' is null from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the taps answer what they can'); end if;
  perform public.agent_fv_fact(fv, 'insulation', '["Ceiling", "Partial"]'); if coalesce(( (select description->>'hCeil' = 'Partly' and coalesce(description->>'hUnder', '') = '' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a tap changed, and one taken off'); end if;
  perform public.agent_profile_set(p2, 'hHeat', '"Heat pump (lounge)"'); perform public.agent_fv_room(fv, jsonb_build_object('id', rm, 'base', 'living', 'label', 'Living', 'position', 1, 'tim_class', 'living', 'features', '["Panel heater"]'::jsonb));
  if coalesce(( (select description->>'hHeat' = 'Heat pump (lounge)' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he put on the file himself stands'); end if;
  -- the line the taps made before today goes once the visit is used again, and words he typed never do
  perform public.fv_record(p2, 'pHeat', '"Heat pump; ceiling insulation"', fv, 'First visit: from your taps'); perform public.agent_fv_fact(fv, 'glazing', '["Double"]'); if coalesce(( (select coalesce(description->>'pHeat', '') = '' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the older line made from taps goes'); end if;
  perform public.agent_profile_set(p2, 'pHeat', '"Typed by hand"'); perform public.agent_fv_fact(fv, 'glazing', '["Single"]'); if coalesce(( (select description->>'pHeat' = 'Typed by hand' and description->>'hWin' = 'Single' from public.properties where id = p2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('words he typed stay'); end if;

  if coalesce(( not has_function_privilege('anon', 'public.fv_warm(jsonb, text[], text[])', 'execute') and not has_function_privilege('authenticated', 'public.fv_warm(jsonb, text[], text[])', 'execute') and not has_function_privilege('anon', 'public.warm_line(jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.warm_keys()', 'execute')
    and not has_function_privilege('anon', 'public.fv_compose(uuid, uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_property_export(uuid, boolean)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody outside can call the new parts'); end if;
  if coalesce(( sigs = (select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) from public.signatures s where s.agreement_id <> se)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature there before has changed'); end if;
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, coalesce(nullif(bad, ''), 'none');
end $t$;
