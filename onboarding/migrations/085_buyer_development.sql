-- 085: Buyer development, first pass, the database half (onboarding/BUYER-DEVELOPMENT-PLAN.md). Written and tested on the local
-- stand-in only (tests/buyer-development-rollback.js); NOT applied. The number is a holding number: it is given for real when Tim says yes.
--
-- Additive. Nothing is dropped; no policy, signed record, agreement, sent appraisal, trigger or stored row changes.
--   buyer_plans      one row per property: the summary, headline, ad line, shared vision and when it was agreed, the three campaign lists,
--                    the spaces Tim added, his private note, and a version so two open devices never silently overwrite each other.
--   buyer_profiles   one row per likely buyer (the person the seller had in mind, one the AI drafted, or one Tim added). A buyer taken off
--                    is kept with the day it was removed. The seller's own words are never copied here: they live in the question bank.
--   wd_in_mind       one new question in the bank ("Who did you have in mind for this home?"), with the first visit's story questions.
--   new, Tim only:   agent_buyers_get, agent_buyers_save, agent_buyers_words. Nothing for a vendor, and nothing for anon.
--   replaced, word for word but for its buyers line: appraisal_section_clean (050), so an appraisal can carry the chosen buyers. A section
--                    without them comes out exactly as before.
-- "Agreed together" is kept on the plan (agreed_at, agreed_by), with no property_events row: property_remove_block (058) keeps any file
-- with a recorded history, and a file started by mistake must still come off.
-- The foreign keys take a short lock on properties: give up after 5 seconds rather than let other work queue behind it.
set local lock_timeout = '5s';

do $$ begin
  if md5(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure)) is distinct from '45132c4c6fb40d972c95c7d597d4b7ea' then
    raise exception 'appraisal_section_clean has changed since 050. Copy the new body here, with the buyers line, before applying this';
  end if;
end $$;

-- ── 1. Records ─────────────────────────────────────────────────────────────────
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

-- Tim reads; every write goes through the functions below. Nothing for a vendor or a visitor.
do $$ declare t text; begin
  foreach t in array array['buyer_plans', 'buyer_profiles'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;
-- a file in Removed takes no new plan until it is brought back (058's own guard, as on a first visit or an appraisal)
create trigger removed_file_guard before insert on public.buyer_plans for each row execute function public.guard_removed_file();

-- ── 2. The seller's own words: one question in the bank ────────────────────────
insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
  values ('wd_in_mind', 'Who did you have in mind for this home?', 'text', 'story', 360, true)
  on conflict (key) do nothing;

-- ── 3. Helpers ─────────────────────────────────────────────────────────────────
create function public.buyers_text(v jsonb, p_max int, p_what text) returns text language plpgsql immutable set search_path = public as $$
declare t text;
begin
  if v is null or v = 'null'::jsonb then return ''; end if;
  if jsonb_typeof(v) <> 'string' then raise exception '% has to be words', p_what; end if;
  t := btrim(v #>> '{}', E' \n\r\t');
  if length(t) > p_max then raise exception '% is too long (up to % letters)', p_what, p_max; end if;
  return t;
end $$;
-- a short list of lines: words only, blank ones dropped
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
-- how a buyer would use each space: the space and the words, a space with no words left out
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

-- what is on record: the plan and the live buyers, in order
create function public.buyers_json(p_property uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('property_id', p_property,
    'plan', (select to_jsonb(p) - 'last_save' - 'property_id' from public.buyer_plans p where p.property_id = p_property),
    'version', coalesce((select p.version from public.buyer_plans p where p.property_id = p_property), 0),
    'buyers', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'kind', b.kind, 'name', b.name, 'who', b.who, 'why', b.why, 'uses', b.uses, 'chosen', b.chosen,
        'position', b.position, 'premium', b.premium, 'premium_why', b.premium_why, 'note', b.note) order by (b.kind = 'mirror') desc, b.position, b.created_at, b.id), '[]'::jsonb)
      from public.buyer_profiles b where b.property_id = p_property and b.removed_at is null))
$$;

-- the seller's answer to wd_in_mind for one person on the file (or the home as a whole): the newest there is, wherever it was written
create function public.buyers_words_row(p_property uuid, p_person uuid) returns public.qa_answers language sql stable security definer set search_path = public as $$
  select a from public.qa_answers a
   where a.question_key = 'wd_in_mind' and a.property_id = p_property and not a.by_vendor
     and case when p_person is null then a.source_ref = p_property or exists (select 1 from public.first_visits f where f.id = a.source_ref and f.property_id = p_property)
              else a.source_ref = p_person or exists (select 1 from public.first_visit_people x join public.first_visits f on f.id = x.first_visit_id
                                                       where x.id = a.source_ref and x.property_person_id = p_person and f.property_id = p_property) end
   order by a.answered_at desc, a.id limit 1
$$;

-- ── 4. Tim's functions ─────────────────────────────────────────────────────────
-- everything the page shows for one home: the plan, the buyers, the seller's words, and (read only) the first visit's story, its ideal
-- buyer notes and the rooms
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

-- saves the page: the plan's words and every buyer it changed. p_version is the version the page was reading: if the plan has moved on
-- since, nothing is saved and the answer says so with what is on record now ({ok: false, stale: true}). p_save names this save, so the
-- same one sent twice counts once. Only the parts sent change. The shared vision's tick: "agreed" holds the very line that was agreed;
-- a different line, or none, clears it, and a line already agreed keeps its first day.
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

-- the seller's own words, as Tim writes them down: one answer in the question bank for the home, or for the person whose words they are.
-- An answer already there (from any visit) is changed where it is; a new one is filed with the latest first visit, as its story answers
-- are, or with the property when there has been no visit. Blank takes it off. p_was is what the page was reading: if the words on record
-- are neither those nor the new ones, another device changed them, so nothing is saved and the answer says so ({ok: false, stale: true}).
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

-- ── 5. The appraisal: the buyers part may carry the chosen buyers ──────────────
-- 050's, word for word but for the 'buyers' line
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
    when t = 'buyers' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'text', public.ap_s(s->'text'), 'tags', public.ap_lines(s->'tags'),
        -- Buyer development: the chosen buyers (name, who they are, how they'd use each space), the summary and the shared vision,
        -- nothing else. A section without them gives exactly what it gave before (a missing one is null, and nulls are stripped below)
        'people', case when jsonb_typeof(s->'people') = 'array' then (select coalesce(jsonb_agg(jsonb_build_object('name', public.ap_s(b->'name'), 'who', public.ap_s(b->'who'),
            'uses', (select coalesce(jsonb_agg(jsonb_build_object('space', public.ap_s(u->'space'), 'use', public.ap_s(u->'use')) order by k), '[]'::jsonb)
                       from jsonb_array_elements(case when jsonb_typeof(b->'uses') = 'array' then b->'uses' else '[]'::jsonb end) with ordinality as g(u, k)
                      where jsonb_typeof(u) = 'object' and jsonb_typeof(u->'space') = 'string' and jsonb_typeof(u->'use') = 'string' and btrim(u->>'use') <> '')) order by i), '[]'::jsonb)
           from jsonb_array_elements(s->'people') with ordinality as e(b, i)
          where jsonb_typeof(b) = 'object' and jsonb_typeof(b->'name') = 'string' and btrim(b->>'name') <> '') end,
        'summary', public.ap_s(s->'summary'), 'vision', public.ap_s(s->'vision'))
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

-- ── 6. Grants ──────────────────────────────────────────────────────────────────
do $$ declare f text; begin
  foreach f in array array['buyers_text(jsonb,integer,text)', 'buyers_lines(jsonb,integer,integer,text)', 'buyers_uses(jsonb)', 'buyers_json(uuid)', 'buyers_words_row(uuid,uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['agent_buyers_get(uuid)', 'agent_buyers_save(uuid,integer,uuid,jsonb,jsonb)', 'agent_buyers_words(uuid,uuid,text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
