-- Rollback test for the Buyer development migration (085). Run with onboarding/tests/buyer-development-rollback.js, which puts the whole
-- migration inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two
-- shorthands: CHECK (condition, label) and REFUSED (statement, label). Nothing is kept: no table, function, trigger, policy or row.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/buyer-development-practice.sql, this output kept in the repository). It only reads what is already there (counts and
-- fingerprints, to show nothing stored changes but the new tables) and writes invented rows of its own inside the block (addresses
-- "RB n Rbbuyer Street, Rbvale", names "Rb ..."), all undone by the final raise. Nothing is emailed. It prints counts and true or false
-- only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; x text; f text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-bd-stranger@example.com","sub":"44444444-4444-4444-4444-444444444402","role":"authenticated"}';
  fns_before text; trg_before text; pol_before text; props_before text; ags_before text; sig_before text; pev_before int; qa_before text; qq_before text; apv_before text; samples jsonb; sample_before text;
  pa uuid; pb uuid; pc uuid; fv uuid := gen_random_uuid(); p1 uuid; p2 uuid; k1 uuid := gen_random_uuid();
  m uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); b2 uuid := gen_random_uuid(); b3 uuid := gen_random_uuid(); s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); t1 timestamptz;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.buyer_plans') is not null then raise exception 'STOPPED: Buyer development is already applied here'; end if;
  -- what must not change (the one function it replaces is left out here and checked by what it gives, below)
  select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_section_clean';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.key), '')) into qq_before from public.qa_questions q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into apv_before from public.appraisal_views q;
  select count(*) into pev_before from public.property_events;
  -- every section of every appraisal on file, and one of each kind made up here, as the function gives them now
  samples := '[{"type":"buyers","stage":2,"text":"Rb words.\n\nMore.","tags":["Rb one",{"text":"Rb two","ticked":true},{"text":"Rb no","ticked":false}],"private":"Rb hidden"},{"type":"buyers"},{"type":"buyers","text":5,"tags":"x"},{"type":"para","text":"Rb"},{"type":"list","items":["a"]},{"type":"heard","stage":1,"items":["b"]},{"type":"unknown"},"x",null]'::jsonb;
  select md5(coalesce(string_agg(coalesce(public.appraisal_section_clean(z.s)::text, 'null'), '|' order by z.o, z.i), '')) into sample_before
    from (select ''::text o, e.i, e.s from jsonb_array_elements(samples) with ordinality e(s, i)
          union all select v.id::text, e.i, e.s from public.appraisal_views v, jsonb_array_elements(v.sections) with ordinality e(s, i)) z;
  -- an invented home already on file, with a first visit and two people
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbbuyer Street, Rbvale') returning id into pa;
  insert into public.properties (address) values ('RB 2 Rbbuyer Street, Rbvale') returning id into pb;
  insert into public.properties (address) values ('RB 3 Rbbuyer Street, Rbvale') returning id into pc;
  insert into public.property_people (property_id, position, legal_name, pref_name, role, source) values (pa, 1, 'Rb Owner One', 'Rbone', 'owner', 'appraisal') returning id into p1;
  insert into public.property_people (property_id, position, legal_name, pref_name, role, source) values (pa, 2, 'Rb Owner Two', '', 'owner', 'appraisal') returning id into p2;
  insert into public.first_visits (id, property_id, started_from) values (fv, pa, 'address');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (k1, fv, p1);
  insert into public.property_rooms (id, property_id, base, label, position) values (gen_random_uuid(), pa, 'kitchen', 'Kitchen', 1), (gen_random_uuid(), pa, 'garage', 'Garage', 2);
  perform public.agent_fv_answer(fv, k1, 'story_bought', '"Rb we liked the sun"'::jsonb);
  perform public.agent_fv_answer(fv, null, 'ib_hobbies', '"Rb gardening"'::jsonb);
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select count(*) into pev_before from public.property_events;

  -- ── apply 085 ──
  execute $mig$set local lock_timeout = '5s';

do $$ begin
  if md5(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure)) is distinct from '45132c4c6fb40d972c95c7d597d4b7ea' then
    raise exception 'appraisal_section_clean has changed since 050. Copy the new body here, with the buyers line, before applying this';
  end if;
end $$;

create table public.buyer_plans (
  property_id uuid primary key references public.properties(id) on delete cascade,
  summary text not null default '' check (length(summary) <= 1500),
  headline text not null default '' check (length(headline) <= 120),
  ad_line text not null default '' check (length(ad_line) <= 400),
  vision text not null default '' check (length(vision) <= 300),
  agreed_at timestamptz,
  agreed_by text,
  shots jsonb not null default '[]'::jsonb check (jsonb_typeof(shots) = 'array'),       -- the photo shot list
  tips jsonb not null default '[]'::jsonb check (jsonb_typeof(tips) = 'array'),         -- presentation tips
  targets jsonb not null default '[]'::jsonb check (jsonb_typeof(targets) = 'array'),   -- who to target
  spaces jsonb not null default '[]'::jsonb check (jsonb_typeof(spaces) = 'array'),     -- the spaces Tim added to the property's own rooms
  private_note text not null default '' check (length(private_note) <= 4000),
  version integer not null default 1 check (version >= 1),
  last_save uuid,                                                                       -- so a save sent twice (no signal) counts once
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by text not null default '',
  check (agreed_at is null or btrim(vision) <> '')
);
create table public.buyer_profiles (
  id uuid primary key,                                                                  -- made on the device, so a new card keeps its id offline
  property_id uuid not null references public.properties(id) on delete cascade,
  kind text not null check (kind in ('mirror', 'ai', 'tim')),
  name text not null default '' check (length(name) <= 80),
  who text not null default '' check (length(who) <= 600),
  why text not null default '' check (length(why) <= 600),
  uses jsonb not null default '[]'::jsonb check (jsonb_typeof(uses) = 'array'),         -- [{space, use}]
  chosen boolean not null default false,
  position integer not null default 0 check (position between 0 and 100),
  premium integer check (premium between 1 and 10),                                     -- who would pay a premium: 1 first
  premium_why text not null default '' check (length(premium_why) <= 200),
  note text not null default '' check (length(note) <= 1000),                           -- private
  removed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by text not null default ''
);
create index buyer_profiles_property on public.buyer_profiles (property_id, position);
create unique index buyer_profiles_one_mirror on public.buyer_profiles (property_id) where kind = 'mirror' and removed_at is null;

do $$ declare t text; begin
  foreach t in array array['buyer_plans', 'buyer_profiles'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;
create trigger removed_file_guard before insert on public.buyer_plans for each row execute function public.guard_removed_file();

insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
  values ('wd_in_mind', 'Who did you have in mind for this home?', 'text', 'story', 360, true)
  on conflict (key) do nothing;

create function public.buyers_text(v jsonb, p_max int, p_what text) returns text language plpgsql immutable set search_path = public as $$
declare t text;
begin
  if v is null or v = 'null'::jsonb then return ''; end if;
  if jsonb_typeof(v) <> 'string' then raise exception '% has to be words', p_what; end if;
  t := btrim(v #>> '{}', E' \n\r\t');
  if length(t) > p_max then raise exception '% is too long (up to % letters)', p_what, p_max; end if;
  return t;
end $$;
create function public.buyers_lines(v jsonb, p_count int, p_max int, p_what text) returns jsonb language plpgsql immutable set search_path = public as $$
declare x jsonb; o jsonb := '[]'::jsonb; t text;
begin
  if v is null or v = 'null'::jsonb then return o; end if;
  if jsonb_typeof(v) <> 'array' then raise exception '% has to be a list', p_what; end if;
  for x in select value from jsonb_array_elements(v) loop
    t := public.buyers_text(x, p_max, 'A line in ' || p_what);
    if t <> '' then o := o || to_jsonb(t); end if;
  end loop;
  if jsonb_array_length(o) > p_count then raise exception '% holds up to % lines', p_what, p_count; end if;
  return o;
end $$;
create function public.buyers_uses(v jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare x jsonb; o jsonb := '[]'::jsonb; a text; b text;
begin
  if v is null or v = 'null'::jsonb then return o; end if;
  if jsonb_typeof(v) <> 'array' then raise exception 'The spaces have to be a list'; end if;
  for x in select value from jsonb_array_elements(v) loop
    if jsonb_typeof(x) <> 'object' then raise exception 'Each space needs its name and how it would be used'; end if;
    a := public.buyers_text(x->'space', 60, 'The space'); b := public.buyers_text(x->'use', 400, 'How a space would be used');
    if a <> '' and b <> '' then o := o || jsonb_build_object('space', a, 'use', b); end if;
  end loop;
  if jsonb_array_length(o) > 40 then raise exception 'Up to 40 spaces for each buyer'; end if;
  return o;
end $$;

create function public.buyers_json(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('property_id', p_property,
    'plan', (select to_jsonb(p) - 'last_save' - 'property_id' from public.buyer_plans p where p.property_id = p_property),
    'version', coalesce((select p.version from public.buyer_plans p where p.property_id = p_property), 0),
    'buyers', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'kind', b.kind, 'name', b.name, 'who', b.who, 'why', b.why, 'uses', b.uses, 'chosen', b.chosen,
        'position', b.position, 'premium', b.premium, 'premium_why', b.premium_why, 'note', b.note) order by (b.kind = 'mirror') desc, b.position, b.created_at, b.id), '[]'::jsonb)
      from public.buyer_profiles b where b.property_id = p_property and b.removed_at is null))
$$;

create function public.buyers_words_row(p_property uuid, p_person uuid) returns public.qa_answers language sql stable security definer set search_path = public as $$
  select a from public.qa_answers a
   where a.question_key = 'wd_in_mind' and a.property_id = p_property and not a.by_vendor
     and case when p_person is null then a.source_ref = p_property or exists (select 1 from public.first_visits f where f.id = a.source_ref and f.property_id = p_property)
              else a.source_ref = p_person or exists (select 1 from public.first_visit_people x join public.first_visits f on f.id = x.first_visit_id
                                                       where x.id = a.source_ref and x.property_person_id = p_person and f.property_id = p_property) end
   order by a.answered_at desc, a.id limit 1
$$;

create function public.agent_buyers_get(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.properties where id = p_property) then raise exception 'Property not found'; end if;
  o := public.buyers_json(p_property);
  return o || jsonb_build_object(
    'address', (select address from public.properties where id = p_property),
    'visit', (select f.id from public.first_visits f where f.property_id = p_property order by f.started_at desc, f.id limit 1),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', pp.id, 'name', coalesce(nullif(btrim(pp.pref_name), ''), pp.legal_name)) order by pp.position, pp.created_at, pp.id), '[]'::jsonb)
      from public.property_people pp where pp.property_id = p_property and pp.role <> 'former' and btrim(coalesce(nullif(btrim(pp.pref_name), ''), pp.legal_name, '')) <> ''),
    'words', (select coalesce(jsonb_agg(jsonb_build_object('person', z.person, 'text', (z.r).value #>> '{}', 'at', (z.r).answered_at) order by z.person nulls first), '[]'::jsonb)
      from (select w.person, public.buyers_words_row(p_property, w.person) as r
              from (select null::uuid as person union all select pp.id from public.property_people pp where pp.property_id = p_property and pp.role <> 'former') w) z
     where (z.r).id is not null),
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('key', a.question_key, 'text', q.text, 'grp', q.grp, 'value', a.value, 'at', a.answered_at,
        'who', (select coalesce(nullif(btrim(pp.pref_name), ''), pp.legal_name) from public.first_visit_people x join public.property_people pp on pp.id = x.property_person_id where x.id = a.source_ref)) order by q.position, a.answered_at desc, a.id), '[]'::jsonb)
      from public.qa_answers a join public.qa_questions q on q.key = a.question_key
     where a.property_id = p_property and a.source <> 'appraisal_priorities' and (q.grp in ('story', 'ideal_buyers') or q.key = 'ideal_for') and q.key <> 'wd_in_mind'),
    'rooms', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'label', r.label) order by r.position, r.created_at, r.id), '[]'::jsonb)
      from public.property_rooms r where r.property_id = p_property and r.archived_at is null));
end $$;

create function public.agent_buyers_save(p_property uuid, p_version int, p_save uuid, p_plan jsonb, p_buyers jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.buyer_plans; b public.buyer_profiles; x jsonb; me text := coalesce(auth.jwt()->>'email', 'agent'); d jsonb := coalesce(p_plan, '{}'::jsonb); n int; bid uuid; v text; ag text; k text; fresh boolean := false;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(d) <> 'object' or jsonb_typeof(coalesce(p_buyers, '[]'::jsonb)) <> 'array' then raise exception 'That didn''t look like a buyer plan'; end if;
  if length(d::text) + length(coalesce(p_buyers::text, '')) > 200000 then raise exception 'Too much to save at once'; end if;
  if not exists (select 1 from public.properties where id = p_property) then raise exception 'Property not found'; end if;
  if public.property_is_removed(p_property) then raise exception 'This property file is in Removed. Bring it back first'; end if;
  perform pg_advisory_xact_lock(hashtext('buyers:' || p_property::text));
  select * into p from public.buyer_plans where property_id = p_property for update;
  if found and p_save is not null and p.last_save = p_save then return public.buyers_json(p_property) || jsonb_build_object('ok', true); end if;
  if coalesce(p.version, 0) <> coalesce(p_version, 0) then return public.buyers_json(p_property) || jsonb_build_object('ok', false, 'stale', true); end if;
  if p.property_id is null then
    insert into public.buyer_plans (property_id, updated_by) values (p_property, me) returning * into p; fresh := true;
  end if;
  foreach k in array array(select jsonb_object_keys(d)) loop
    if k not in ('summary', 'headline', 'ad_line', 'vision', 'agreed', 'shots', 'tips', 'targets', 'spaces', 'private_note') then raise exception 'Unknown part of the plan: %', left(k, 40); end if;
  end loop;
  if d ? 'summary' then p.summary := public.buyers_text(d->'summary', 1500, 'The summary'); end if;
  if d ? 'headline' then p.headline := public.buyers_text(d->'headline', 120, 'The headline'); end if;
  if d ? 'ad_line' then p.ad_line := public.buyers_text(d->'ad_line', 400, 'The sample ad line'); end if;
  if d ? 'private_note' then p.private_note := public.buyers_text(d->'private_note', 4000, 'Your private note'); end if;
  if d ? 'shots' then p.shots := public.buyers_lines(d->'shots', 20, 300, 'the photo shot list'); end if;
  if d ? 'tips' then p.tips := public.buyers_lines(d->'tips', 20, 300, 'the presentation tips'); end if;
  if d ? 'targets' then p.targets := public.buyers_lines(d->'targets', 20, 300, 'who to target'); end if;
  if d ? 'spaces' then p.spaces := public.buyers_lines(d->'spaces', 20, 60, 'the spaces you added'); end if;
  if d ? 'vision' then
    v := regexp_replace(public.buyers_text(d->'vision', 300, 'The shared vision'), '\s+', ' ', 'g');
    if v is distinct from p.vision then p.agreed_at := null; p.agreed_by := null; end if;
    p.vision := v;
  end if;
  if d ? 'agreed' then
    ag := regexp_replace(public.buyers_text(d->'agreed', 300, 'The line you agreed'), '\s+', ' ', 'g');
    if ag <> '' and ag = p.vision then p.agreed_by := case when p.agreed_at is null then me else p.agreed_by end; p.agreed_at := coalesce(p.agreed_at, now());
    else p.agreed_at := null; p.agreed_by := null; end if;
  end if;
  for x in select value from jsonb_array_elements(coalesce(p_buyers, '[]'::jsonb)) loop
    if jsonb_typeof(x) <> 'object' or coalesce(x->>'id', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Each buyer needs their own id'; end if;
    bid := (x->>'id')::uuid; b := null;
    select * into b from public.buyer_profiles where id = bid for update;
    if b.id is not null and b.property_id <> p_property then raise exception 'That buyer belongs to another home'; end if;
    if b.id is null then
      if coalesce(x->>'kind', '') not in ('mirror', 'ai', 'tim') then raise exception 'Say where the buyer came from'; end if;
      if x->'removed' = 'true'::jsonb then continue; end if;   -- added and taken off again before it was ever saved
      b.id := bid; b.property_id := p_property; b.kind := x->>'kind'; b.name := ''; b.who := ''; b.why := ''; b.uses := '[]'::jsonb; b.chosen := false; b.position := 0; b.premium_why := ''; b.note := '';
      b.created_at := now();
    end if;
    if x ? 'name' then b.name := regexp_replace(public.buyers_text(x->'name', 80, 'A buyer''s name'), '\s+', ' ', 'g'); end if;
    if x ? 'who' then b.who := public.buyers_text(x->'who', 600, 'Who they are'); end if;
    if x ? 'why' then b.why := public.buyers_text(x->'why', 600, 'Why this home'); end if;
    if x ? 'note' then b.note := public.buyers_text(x->'note', 1000, 'The private note'); end if;
    if x ? 'premium_why' then b.premium_why := public.buyers_text(x->'premium_why', 200, 'Why they''d pay a premium'); end if;
    if x ? 'uses' then b.uses := public.buyers_uses(x->'uses'); end if;
    if x ? 'chosen' then b.chosen := (x->'chosen' = 'true'::jsonb); end if;
    if x ? 'position' then
      if jsonb_typeof(x->'position') <> 'number' then raise exception 'The order has to be a number'; end if;
      b.position := least(greatest(trunc((x->>'position')::numeric), 0), 100)::int; end if;
    if x ? 'premium' then
      if jsonb_typeof(x->'premium') not in ('number', 'null') then raise exception 'The order has to be a number'; end if;
      b.premium := case when jsonb_typeof(x->'premium') = 'number' then least(greatest(trunc((x->>'premium')::numeric), 1), 10)::int end; end if;
    if x ? 'removed' then b.removed_at := case when x->'removed' = 'true'::jsonb then coalesce(b.removed_at, now()) end; end if;
    insert into public.buyer_profiles as t (id, property_id, kind, name, who, why, uses, chosen, position, premium, premium_why, note, removed_at, created_at, updated_at, updated_by)
      values (b.id, b.property_id, b.kind, b.name, b.who, b.why, b.uses, b.chosen, b.position, b.premium, b.premium_why, b.note, b.removed_at, b.created_at, now(), me)
      on conflict (id) do update set name = excluded.name, who = excluded.who, why = excluded.why, uses = excluded.uses, chosen = excluded.chosen, position = excluded.position,
        premium = excluded.premium, premium_why = excluded.premium_why, note = excluded.note, removed_at = excluded.removed_at, updated_at = now(), updated_by = excluded.updated_by
        where t.id = excluded.id and t.property_id = p_property;
  end loop;
  select count(*) into n from public.buyer_profiles where property_id = p_property and removed_at is null and kind <> 'mirror';
  if n > 5 then raise exception 'Up to five buyers, besides the person they had in mind'; end if;
  update public.buyer_plans set summary = p.summary, headline = p.headline, ad_line = p.ad_line, vision = p.vision, agreed_at = p.agreed_at, agreed_by = p.agreed_by, shots = p.shots,
      tips = p.tips, targets = p.targets, spaces = p.spaces, private_note = p.private_note, version = case when fresh then 1 else p.version + 1 end, last_save = p_save, updated_at = now(), updated_by = me
    where property_id = p_property;
  return public.buyers_json(p_property) || jsonb_build_object('ok', true);
end $$;

create function public.agent_buyers_words(p_property uuid, p_person uuid, p_value text, p_was text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.qa_answers; fv uuid; ref uuid; src text; cid uuid; t text := btrim(coalesce(p_value, ''), E' \n\r\t'); me text := coalesce(auth.jwt()->>'email', 'agent');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.properties where id = p_property) then raise exception 'Property not found'; end if;
  if public.property_is_removed(p_property) then raise exception 'This property file is in Removed. Bring it back first'; end if;
  if length(t) > 4000 then raise exception 'Up to 4000 letters'; end if;
  if p_person is not null then
    select contact_id into cid from public.property_people where id = p_person and property_id = p_property and role <> 'former';
    if not found then raise exception 'That person isn''t on this property file'; end if;
  end if;
  perform pg_advisory_xact_lock(hashtext('buyers:' || p_property::text));
  a := public.buyers_words_row(p_property, p_person);
  if p_was is not null and coalesce(btrim(a.value #>> '{}', E' \n\r\t'), '') not in (btrim(p_was, E' \n\r\t'), t) then
    return jsonb_build_object('ok', false, 'stale', true, 'person', p_person, 'text', coalesce(a.value #>> '{}', ''), 'at', a.answered_at);
  end if;
  if a.id is not null then src := a.source; ref := a.source_ref;
  else
    select f.id into fv from public.first_visits f where f.property_id = p_property order by f.started_at desc, f.id limit 1;
    if p_person is null then ref := coalesce(fv, p_property);
    else ref := coalesce((select x.id from public.first_visit_people x where x.first_visit_id = fv and x.property_person_id = p_person order by x.created_at, x.id limit 1), p_person); end if;
    src := case when ref in (p_property, p_person) then 'tim' else 'first_visit' end;
  end if;
  perform public.qa_put('wd_in_mind', p_property, cid, to_jsonb(t), src, ref, false, me);
  a := public.buyers_words_row(p_property, p_person);
  return jsonb_build_object('ok', true, 'person', p_person, 'text', coalesce(a.value #>> '{}', ''), 'at', a.answered_at);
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
    when t = 'buyers' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'text', public.ap_s(s->'text'), 'tags', public.ap_lines(s->'tags'),
        'people', case when jsonb_typeof(s->'people') = 'array' then (select coalesce(jsonb_agg(jsonb_build_object('name', public.ap_s(b->'name'), 'who', public.ap_s(b->'who'),
            'uses', (select coalesce(jsonb_agg(jsonb_build_object('space', public.ap_s(u->'space'), 'use', public.ap_s(u->'use')) order by k), '[]'::jsonb)
                       from jsonb_array_elements(case when jsonb_typeof(b->'uses') = 'array' then b->'uses' else '[]'::jsonb end) with ordinality as g(u, k)
                      where jsonb_typeof(u) = 'object' and jsonb_typeof(u->'space') = 'string' and jsonb_typeof(u->'use') = 'string' and btrim(u->>'use') <> '')) order by i), '[]'::jsonb)
           from jsonb_array_elements(s->'people') with ordinality as e(b, i)
          where jsonb_typeof(b) = 'object' and jsonb_typeof(b->'name') = 'string' and btrim(b->>'name') <> '') end,
        'summary', public.ap_s(s->'summary'), 'vision', public.ap_s(s->'vision'))
    when t = 'reviews' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'max', public.ap_n(s->'max'))
    when t = 'prep' then jsonb_build_object('items', (select coalesce(jsonb_agg(jsonb_build_object('what', public.ap_s(q->'what'), 'why', public.ap_s(q->'why'), 'cost', public.ap_s(q->'cost'),
          'who', public.ap_s(q->'who'), 'tag', case when q->>'tag' = 'plan' then 'plan' else 'rec' end) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(q, i)
                  where jsonb_typeof(q) = 'object' and jsonb_typeof(q->'what') = 'string' and btrim(q->>'what') <> ''))
    when t = 'docs' then jsonb_build_object('items', public.ap_docs_items(s->'items'))
    when t = 'closer' then jsonb_build_object('heading', public.ap_s(s->'heading'), 'feeBlurb', public.ap_s(s->'feeBlurb'), 'button', public.ap_s(s->'button'), 'signoff', public.ap_s(s->'signoff'),
        'start', case when jsonb_typeof(s->'start') = 'string' and (s->>'start') ~ '^\d{4}-\d{2}-\d{2}$' then s->'start' end)
    else null end;
  if o is null then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('type', t) || o);
end $$;

do $$ declare f text; begin
  foreach f in array array['buyers_text(jsonb,integer,text)', 'buyers_lines(jsonb,integer,integer,text)', 'buyers_uses(jsonb)', 'buyers_json(uuid)', 'buyers_words_row(uuid,uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['agent_buyers_get(uuid)', 'agent_buyers_save(uuid,integer,uuid,jsonb,jsonb)', 'agent_buyers_words(uuid,uuid,text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;$mig$;

  -- 1. nothing that was there changed
  if coalesce(((select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_section_clean'
      and p.proname not in ('buyers_text', 'buyers_lines', 'buyers_uses', 'buyers_json', 'buyers_words_row', 'agent_buyers_get', 'agent_buyers_save', 'agent_buyers_words')) = fns_before), false) then out := out || 'every other function as it was; '; else bad := bad + 1; out := out || 'EVERY OTHER FUNCTION AS IT WAS IS WRONG; '; end if;
  if coalesce(((select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgrelid <> 'public.buyer_plans'::regclass) = trg_before), false) then out := out || 'every trigger as it was; '; else bad := bad + 1; out := out || 'EVERY TRIGGER AS IT WAS IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.tablename not in ('buyer_plans', 'buyer_profiles')) = pol_before), false) then out := out || 'every policy as it was; '; else bad := bad + 1; out := out || 'EVERY POLICY AS IT WAS IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q) = props_before), false) then out := out || 'no property changed; '; else bad := bad + 1; out := out || 'NO PROPERTY CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q) = ags_before), false) then out := out || 'no agreement changed; '; else bad := bad + 1; out := out || 'NO AGREEMENT CHANGED IS WRONG; '; end if;
  if coalesce(((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before), false) then out := out || 'no signature changed; '; else bad := bad + 1; out := out || 'NO SIGNATURE CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.qa_answers q) = qa_before), false) then out := out || 'no answer changed; '; else bad := bad + 1; out := out || 'NO ANSWER CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.key), '')) from public.qa_questions q where q.key <> 'wd_in_mind') = qq_before), false) then out := out || 'no other question changed; '; else bad := bad + 1; out := out || 'NO OTHER QUESTION CHANGED IS WRONG; '; end if;
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q) = apv_before), false) then out := out || 'no appraisal changed; '; else bad := bad + 1; out := out || 'NO APPRAISAL CHANGED IS WRONG; '; end if;
  if coalesce((exists (select 1 from public.qa_questions where key = 'wd_in_mind' and grp = 'story' and vendor_visible and active)), false) then out := out || 'the new question is in the bank; '; else bad := bad + 1; out := out || 'THE NEW QUESTION IS IN THE BANK IS WRONG; '; end if;
  if coalesce(((select count(*) from public.buyer_plans) = 0 and (select count(*) from public.buyer_profiles) = 0), false) then out := out || 'no plan made for any home; '; else bad := bad + 1; out := out || 'NO PLAN MADE FOR ANY HOME IS WRONG; '; end if;

  -- 2. the appraisal's sections come out exactly as before, and only the plan's own keys are new
  if coalesce(((select md5(coalesce(string_agg(coalesce(public.appraisal_section_clean(z.s)::text, 'null'), '|' order by z.o, z.i), ''))
    from (select ''::text o, e.i, e.s from jsonb_array_elements(samples) with ordinality e(s, i)
          union all select v.id::text, e.i, e.s from public.appraisal_views v, jsonb_array_elements(v.sections) with ordinality e(s, i)) z) = sample_before), false) then out := out || 'every section on file gives the same as before; '; else bad := bad + 1; out := out || 'EVERY SECTION ON FILE GIVES THE SAME AS BEFORE IS WRONG; '; end if;
  j := public.appraisal_section_clean('{"type":"buyers","stage":2,"people":[{"name":"Rb makers","who":"Rb who","why":"RBHIDDEN","premium":1,"premium_why":"RBHIDDEN","note":"RBHIDDEN","uses":[{"space":"Garage","use":"Rb workshop","x":"RBHIDDEN"},{"space":"Hall"},{"space":"Hall","use":" "}]},{"who":"no name"},{"name":" "}],"summary":"Rb sum","vision":"Rb line","targets":["RBHIDDEN"],"headline":"RBHIDDEN","private_note":"RBHIDDEN"}'::jsonb);
  if coalesce((j = '{"type":"buyers","stage":2,"tags":[],"people":[{"name":"Rb makers","who":"Rb who","uses":[{"space":"Garage","use":"Rb workshop"}]}],"summary":"Rb sum","vision":"Rb line"}'::jsonb), false) then out := out || 'a plan section keeps only names, who, uses, summary and vision; '; else bad := bad + 1; out := out || 'A PLAN SECTION KEEPS ONLY NAMES, WHO, USES, SUMMARY AND VISION IS WRONG; '; end if;

  -- 3. who may use it
  foreach f in array array['agent_buyers_get(uuid)', 'agent_buyers_save(uuid,integer,uuid,jsonb,jsonb)', 'agent_buyers_words(uuid,uuid,text,text)', 'buyers_json(uuid)', 'buyers_words_row(uuid,uuid)', 'buyers_text(jsonb,integer,text)', 'buyers_lines(jsonb,integer,integer,text)', 'buyers_uses(jsonb)'] loop
    if has_function_privilege('anon', 'public.' || f, 'execute') then bad := bad + 1; out := out || 'ANON CAN RUN ' || upper(f) || '; '; end if;
    if has_function_privilege('authenticated', 'public.' || f, 'execute') is distinct from (f like 'agent_%') then bad := bad + 1; out := out || 'WRONG GRANT ON ' || upper(f) || '; '; end if;
  end loop;
  if coalesce(((select bool_and(c.relrowsecurity) from pg_class c where c.oid in ('public.buyer_plans'::regclass, 'public.buyer_profiles'::regclass))), false) then out := out || 'row level security on both tables; '; else bad := bad + 1; out := out || 'ROW LEVEL SECURITY ON BOTH TABLES IS WRONG; '; end if;
  if coalesce((not has_table_privilege('anon', 'public.buyer_plans', 'select') and not has_table_privilege('anon', 'public.buyer_profiles', 'select') and not has_table_privilege('authenticated', 'public.buyer_plans', 'insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.buyer_profiles', 'insert, update, delete, truncate')), false) then out := out || 'nobody writes the tables directly, anon reads nothing; '; else bad := bad + 1; out := out || 'NOBODY WRITES THE TABLES DIRECTLY, ANON READS NOTHING IS WRONG; '; end if;
  if coalesce(((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent_buyers_%' and p.prosecdef and p.proconfig::text like '%search_path=public%') = 3), false) then out := out || 'the three functions fix their search path; '; else bad := bad + 1; out := out || 'THE THREE FUNCTIONS FIX THEIR SEARCH PATH IS WRONG; '; end if;
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_buyers_get(pa); bad := bad + 1; out := out || 'A STRANGER READING WAS ALLOWED; '; exception when others then out := out || 'a stranger reading: refused; '; end;
  begin perform public.agent_buyers_save(pa, 0, s1, '{"summary":"Rb"}'::jsonb, '[]'::jsonb); bad := bad + 1; out := out || 'A STRANGER SAVING WAS ALLOWED; '; exception when others then out := out || 'a stranger saving: refused; '; end;
  begin perform public.agent_buyers_words(pa, null, 'Rb'); bad := bad + 1; out := out || 'A STRANGER WRITING THE WORDS WAS ALLOWED; '; exception when others then out := out || 'a stranger writing the words: refused; '; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 4. reading a home with nothing yet
  j := public.agent_buyers_get(pa);
  if coalesce(((j->>'version')::int = 0 and jsonb_typeof(j->'plan') = 'null' and j->'buyers' = '[]'::jsonb and j->'words' = '[]'::jsonb), false) then out := out || 'nothing yet reads as nothing; '; else bad := bad + 1; out := out || 'NOTHING YET READS AS NOTHING IS WRONG; '; end if;
  if coalesce((jsonb_array_length(j->'people') = 2 and j->'people'->0->>'name' = 'Rbone' and j->'people'->1->>'name' = 'Rb Owner Two'), false) then out := out || 'the people on the file; '; else bad := bad + 1; out := out || 'THE PEOPLE ON THE FILE IS WRONG; '; end if;
  if coalesce((jsonb_array_length(j->'answers') = 2 and j->'answers'->0->>'key' = 'story_bought' and j->'answers'->0->>'who' = 'Rbone' and j->'answers'->1->>'grp' = 'ideal_buyers'), false) then out := out || 'the visit''s story and ideal buyer notes; '; else bad := bad + 1; out := out || 'THE VISIT''S STORY AND IDEAL BUYER NOTES IS WRONG; '; end if;
  if coalesce(((select string_agg(q->>'label', ',') from jsonb_array_elements(j->'rooms') q) = 'Kitchen,Garage' and (j->>'visit')::uuid = fv), false) then out := out || 'the rooms and the visit; '; else bad := bad + 1; out := out || 'THE ROOMS AND THE VISIT IS WRONG; '; end if;
  begin perform public.agent_buyers_get(gen_random_uuid()); bad := bad + 1; out := out || 'A HOME THAT ISN''T THERE WAS ALLOWED; '; exception when others then out := out || 'a home that isn''t there: refused; '; end;

  -- 5. saving, the version, and the same save twice
  j := public.agent_buyers_save(pa, 0, s1, jsonb_build_object('summary', '  Rb summary  ', 'vision', 'Rb the   makers'' home', 'shots', '["Rb truck at the door"," "]'::jsonb, 'spaces', '["Rb loft"]'::jsonb),
    jsonb_build_array(jsonb_build_object('id', m, 'kind', 'mirror', 'name', 'Someone like you', 'chosen', true), jsonb_build_object('id', b1, 'kind', 'ai', 'name', 'Rb makers', 'who', 'Rb who', 'uses', '[{"space":"Garage","use":"Rb shed"},{"space":"Hall","use":""}]'::jsonb, 'position', 1),
      jsonb_build_object('id', b2, 'kind', 'tim', 'name', 'Rb walkers', 'position', 0, 'premium', 1, 'premium_why', 'Rb hill')));
  if coalesce(((j->>'ok')::boolean and (j->>'version')::int = 1 and j->'plan'->>'summary' = 'Rb summary' and j->'plan'->>'vision' = 'Rb the makers'' home' and j->'plan'->'shots' = '["Rb truck at the door"]'::jsonb), false) then out := out || 'the first save; '; else bad := bad + 1; out := out || 'THE FIRST SAVE IS WRONG; '; end if;
  if coalesce(((select string_agg(q->>'name', ',') from jsonb_array_elements(j->'buyers') q) = 'Someone like you,Rb walkers,Rb makers' and j->'buyers'->2->'uses' = '[{"space":"Garage","use":"Rb shed"}]'::jsonb), false) then out := out || 'the buyers in order, the mirror first, empty spaces skipped; '; else bad := bad + 1; out := out || 'THE BUYERS IN ORDER, THE MIRROR FIRST, EMPTY SPACES SKIPPED IS WRONG; '; end if;
  if coalesce((not (j->'plan' ? 'last_save')), false) then out := out || 'the save''s own name stays inside; '; else bad := bad + 1; out := out || 'THE SAVE''S OWN NAME STAYS INSIDE IS WRONG; '; end if;
  j2 := public.agent_buyers_save(pa, 0, s1, '{"summary":"RBTWICE"}'::jsonb, '[]'::jsonb);
  if coalesce(((j2->>'ok')::boolean and (j2->>'version')::int = 1 and j2->'plan'->>'summary' = 'Rb summary'), false) then out := out || 'the same save sent twice counts once; '; else bad := bad + 1; out := out || 'THE SAME SAVE SENT TWICE COUNTS ONCE IS WRONG; '; end if;
  j2 := public.agent_buyers_save(pa, 0, s2, '{"summary":"RBSTALE"}'::jsonb, jsonb_build_array(jsonb_build_object('id', b1, 'name', 'RBSTALE')));
  if coalesce(((j2->>'ok')::boolean = false and (j2->>'stale')::boolean and j2->'plan'->>'summary' = 'Rb summary' and not exists (select 1 from public.buyer_profiles where name = 'RBSTALE')), false) then out := out || 'a stale save changes nothing and says so; '; else bad := bad + 1; out := out || 'A STALE SAVE CHANGES NOTHING AND SAYS SO IS WRONG; '; end if;
  j := public.agent_buyers_save(pa, 1, s2, '{"headline":"To make things"}'::jsonb, jsonb_build_array(jsonb_build_object('id', b1, 'chosen', true)));
  if coalesce(((j->>'version')::int = 2 and j->'plan'->>'summary' = 'Rb summary' and j->'plan'->>'headline' = 'To make things' and (select chosen and name = 'Rb makers' and kind = 'ai' from public.buyer_profiles where id = b1)), false) then out := out || 'only the parts sent change; '; else bad := bad + 1; out := out || 'ONLY THE PARTS SENT CHANGE IS WRONG; '; end if;

  -- 6. agreed together: the line, the day it was agreed, and what clears it
  j := public.agent_buyers_save(pa, 2, gen_random_uuid(), '{"agreed":"Rb the makers'' home"}'::jsonb, null);
  if coalesce(((select agreed_at is not null and agreed_by <> '' from public.buyer_plans where property_id = pa)), false) then out := out || 'agreed keeps the day; '; else bad := bad + 1; out := out || 'AGREED KEEPS THE DAY IS WRONG; '; end if;
  update public.buyer_plans set agreed_at = now() - interval '3 days' where property_id = pa returning agreed_at into t1;
  j := public.agent_buyers_save(pa, 3, gen_random_uuid(), '{"vision":"Rb the makers'' home","agreed":"Rb the makers'' home","summary":"Rb new summary"}'::jsonb, null);
  if coalesce(((select agreed_at = t1 from public.buyer_plans where property_id = pa)), false) then out := out || 'agreeing again keeps the first day; '; else bad := bad + 1; out := out || 'AGREEING AGAIN KEEPS THE FIRST DAY IS WRONG; '; end if;
  j := public.agent_buyers_save(pa, 4, gen_random_uuid(), '{"vision":"Rb another line","agreed":"Rb the makers'' home"}'::jsonb, null);
  if coalesce(((select agreed_at is null and agreed_by is null from public.buyer_plans where property_id = pa)), false) then out := out || 'changing the line clears the tick; '; else bad := bad + 1; out := out || 'CHANGING THE LINE CLEARS THE TICK IS WRONG; '; end if;
  j := public.agent_buyers_save(pa, 5, gen_random_uuid(), '{"agreed":"Rb another line"}'::jsonb, null);
  j := public.agent_buyers_save(pa, 6, gen_random_uuid(), '{"vision":""}'::jsonb, null);
  if coalesce(((select agreed_at is null from public.buyer_plans where property_id = pa)), false) then out := out || 'no line, no tick; '; else bad := bad + 1; out := out || 'NO LINE, NO TICK IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events) = pev_before and public.property_remove_block(pa) = ''), false) then out := out || 'no history row, so a mistaken file can still be removed; '; else bad := bad + 1; out := out || 'NO HISTORY ROW, SO A MISTAKEN FILE CAN STILL BE REMOVED IS WRONG; '; end if;

  -- 7. removed and back, five at most, one mirror, another home's buyer
  j := public.agent_buyers_save(pa, 7, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b2, 'removed', true)));
  if coalesce((jsonb_array_length(j->'buyers') = 2 and (select removed_at is not null and name = 'Rb walkers' from public.buyer_profiles where id = b2)), false) then out := out || 'a buyer taken off is kept, off the page; '; else bad := bad + 1; out := out || 'A BUYER TAKEN OFF IS KEPT, OFF THE PAGE IS WRONG; '; end if;
  j := public.agent_buyers_save(pa, 8, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b2, 'removed', false)));
  if coalesce((jsonb_array_length(j->'buyers') = 3), false) then out := out || 'and comes back; '; else bad := bad + 1; out := out || 'AND COMES BACK IS WRONG; '; end if;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, (select jsonb_agg(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'Rb ' || g)) from generate_series(1, 4) g)); bad := bad + 1; out := out || 'A SIXTH BUYER WAS ALLOWED; '; exception when others then out := out || 'a sixth buyer: refused; '; end;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'mirror'))); bad := bad + 1; out := out || 'A SECOND MIRROR WAS ALLOWED; '; exception when others then out := out || 'a second mirror: refused; '; end;
  begin perform public.agent_buyers_save(pb, 0, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b1, 'name', 'Rb'))); bad := bad + 1; out := out || 'ANOTHER HOME''S BUYER WAS ALLOWED; '; exception when others then out := out || 'another home''s buyer: refused; '; end;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), jsonb_build_object('vision', repeat('x', 301)), null); bad := bad + 1; out := out || 'TOO LONG A LINE WAS ALLOWED; '; exception when others then out := out || 'too long a line: refused; '; end;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"colour":"red"}'::jsonb, null); bad := bad + 1; out := out || 'AN UNKNOWN PART WAS ALLOWED; '; exception when others then out := out || 'an unknown part: refused; '; end;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"shots":"x"}'::jsonb, null); bad := bad + 1; out := out || 'A LIST THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'a list that isn''t one: refused; '; end;
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, '[{"id":"nope","kind":"tim"}]'::jsonb); bad := bad + 1; out := out || 'A BUYER WITH NO ID WAS ALLOWED; '; exception when others then out := out || 'a buyer with no id: refused; '; end;
  if coalesce(((select version from public.buyer_plans where property_id = pa) = 9 and not exists (select 1 from public.buyer_plans where property_id = pb)), false) then out := out || 'a refused save changes nothing; '; else bad := bad + 1; out := out || 'A REFUSED SAVE CHANGES NOTHING IS WRONG; '; end if;

  -- 8. the seller's own words: one record in the question bank, filed as the story answers are
  j := public.agent_buyers_words(pa, p1, '  Rb a young us  ');
  if coalesce((j->>'text' = 'Rb a young us' and (select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa and source = 'first_visit' and source_ref = k1 and not by_vendor) = 1), false) then out := out || 'filed with the visit and the person; '; else bad := bad + 1; out := out || 'FILED WITH THE VISIT AND THE PERSON IS WRONG; '; end if;
  j := public.agent_buyers_words(pa, p1, 'Rb an older us');
  if coalesce(((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 1 and (select value #>> '{}' from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 'Rb an older us'), false) then out := out || 'changed where it is, no second copy; '; else bad := bad + 1; out := out || 'CHANGED WHERE IT IS, NO SECOND COPY IS WRONG; '; end if;
  j := public.agent_buyers_words(pa, p1, 'Rb stale words', 'Rb a young us');
  if coalesce(((j->>'stale')::boolean and j->>'text' = 'Rb an older us' and (select value #>> '{}' from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 'Rb an older us'), false) then out := out || 'words another device changed are not written over; '; else bad := bad + 1; out := out || 'WORDS ANOTHER DEVICE CHANGED ARE NOT WRITTEN OVER IS WRONG; '; end if;
  j := public.agent_buyers_words(pa, p1, 'Rb the same us', 'Rb an older us'); j := public.agent_buyers_words(pa, p1, 'Rb an older us', 'Rb the same us');
  if coalesce(((j->>'ok')::boolean and j->>'text' = 'Rb an older us'), false) then out := out || 'reading the newest words, they save; '; else bad := bad + 1; out := out || 'READING THE NEWEST WORDS, THEY SAVE IS WRONG; '; end if;
  perform public.agent_buyers_words(pa, p2, 'Rb two''s words'); perform public.agent_buyers_words(pa, null, 'Rb both');
  if coalesce(((select string_agg(source || ':' || (source_ref = fv)::text || ':' || (source_ref = p2)::text, ',' order by source, source_ref = fv) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa and source_ref <> k1) = 'first_visit:true:false,tim:false:true'), false) then out := out || 'someone not at the visit, and the home as a whole; '; else bad := bad + 1; out := out || 'SOMEONE NOT AT THE VISIT, AND THE HOME AS A WHOLE IS WRONG; '; end if;
  j := public.agent_buyers_get(pa);
  if coalesce((jsonb_array_length(j->'words') = 3 and jsonb_typeof(j->'words'->0->'person') = 'null' and j->'words'->0->>'text' = 'Rb both'), false) then out := out || 'read back for the page; '; else bad := bad + 1; out := out || 'READ BACK FOR THE PAGE IS WRONG; '; end if;
  if coalesce((not (to_jsonb(j->'buyers')::text like '%older us%')), false) then out := out || 'no copy of the words on a buyer; '; else bad := bad + 1; out := out || 'NO COPY OF THE WORDS ON A BUYER IS WRONG; '; end if;
  perform public.agent_buyers_words(pa, null, ' ');
  if coalesce(((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 2), false) then out := out || 'blank takes it off; '; else bad := bad + 1; out := out || 'BLANK TAKES IT OFF IS WRONG; '; end if;
  perform public.agent_buyers_words(pc, null, 'Rb no visit yet');
  if coalesce(((select source = 'tim' and source_ref = pc from public.qa_answers where question_key = 'wd_in_mind' and property_id = pc)), false) then out := out || 'no visit: filed with the property; '; else bad := bad + 1; out := out || 'NO VISIT: FILED WITH THE PROPERTY IS WRONG; '; end if;
  insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), pc, 'address');
  perform public.agent_buyers_words(pc, null, 'Rb after the visit');
  if coalesce(((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pc) = 1), false) then out := out || 'a visit later changes the same answer; '; else bad := bad + 1; out := out || 'A VISIT LATER CHANGES THE SAME ANSWER IS WRONG; '; end if;
  begin perform public.agent_buyers_words(pb, p1, 'Rb'); bad := bad + 1; out := out || 'SOMEONE FROM ANOTHER FILE WAS ALLOWED; '; exception when others then out := out || 'someone from another file: refused; '; end;

  -- 9. a file in Removed takes nothing until it is back; the plan is there when it is
  perform public.agent_property_shelve(pa, 'remove');
  begin perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"summary":"Rb"}'::jsonb, null); bad := bad + 1; out := out || 'SAVING ON A REMOVED FILE WAS ALLOWED; '; exception when others then out := out || 'saving on a removed file: refused; '; end;
  begin perform public.agent_buyers_words(pa, null, 'Rb'); bad := bad + 1; out := out || 'THE WORDS ON A REMOVED FILE WAS ALLOWED; '; exception when others then out := out || 'the words on a removed file: refused; '; end;
  perform public.agent_property_shelve(pa, 'restore');
  if coalesce(((select version from public.buyer_plans where property_id = pa) = 9 and (select count(*) from public.buyer_profiles where property_id = pa) = 3), false) then out := out || 'the plan comes back with the file; '; else bad := bad + 1; out := out || 'THE PLAN COMES BACK WITH THE FILE IS WRONG; '; end if;

  -- 10. as signed-in people really are: a stranger reads no row, Tim reads his
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', stranger, true);
  if coalesce(((select count(*) from public.buyer_plans) = 0 and (select count(*) from public.buyer_profiles) = 0), false) then out := out || 'a stranger reads no plan; '; else bad := bad + 1; out := out || 'A STRANGER READS NO PLAN IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(((select count(*) from public.buyer_plans) = 1 and (select count(*) from public.buyer_profiles) = 3), false) then out := out || 'tim reads his; '; else bad := bad + 1; out := out || 'TIM READS HIS IS WRONG; '; end if;
  begin update public.buyer_plans set summary = 'x' where property_id = pa; bad := bad + 1; out := out || 'WRITING THE TABLE DIRECTLY WAS ALLOWED; '; exception when others then out := out || 'writing the table directly: refused; '; end;
  execute 'reset role';

  raise exception 'ROLLBACK % wrong. %', bad, out;
end $t$;
