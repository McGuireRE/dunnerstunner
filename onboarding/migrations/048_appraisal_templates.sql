-- 048: appraisal templates (Tim, 1 December 2026). A template is a set-up record that is never sent: the sections and their order, the
-- standard wording (the letter, headings, blurbs, price explanation, closing and the default "Before you sell" items), the marketing
-- plans offered and the one recommended first, the header clip and whether the reviews show. Tim picks one when he starts an appraisal
-- (the portal suggests one from the suburb), and the new appraisal's set-up is a COPY of it: a later change to the template never
-- reaches an appraisal already started, and a sent copy never changes. A template holds set-up only: never property facts,
-- comparables, the price or the vendor's details (appraisal_template_clean keeps only the set-up keys, the same as the portal's
-- APPR.templateClean).
--
-- Additive only: one new table, six new functions, and agent_appraisal_create replaced with one more argument (p_template, default
-- null, so every existing call works unchanged: with no template, exactly the 034 body). No existing column, row, policy, trigger or
-- signed-record protection is changed. Nothing sealed changes: a sealed copy takes only v, market and marketArea from the set-up
-- (appraisal_snapshot_build, unchanged), and the seeded templates write exactly the sections written before templates, so no new look.
--
-- Seeded with three templates, each from today's built-in defaults (the constants in onboarding/src/appraisal-core.js, generic wording
-- only, no vendor data): "Pine Hill suburbs" (Pine Hill, Liberton, Dalmore), "Rest of Dunedin" (the fallback default) and "Bespoke"
-- (unusual or lifestyle properties; the mockup listing and the reviews switched on). Each keeps the line about where Tim lives, which
-- only ever shows on a Pine Hill, Liberton or Dalmore appraisal, so the rest of Dunedin never mentions it, and a Dalmore home started
-- from the fallback still does.
--
-- Row Level Security on; Tim reads the table; only the functions below write it. Every function checks is_agent(), sets its
-- search_path, and is executable by signed-in users only (never public or anon).

create table public.appraisal_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 80),
  suburbs text[] not null default '{}'::text[] check (cardinality(suburbs) <= 40),
  setup jsonb not null default '{"v": 1}'::jsonb check (jsonb_typeof(setup) = 'object'),
  is_default boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint appraisal_templates_default_live check (not (is_default and archived_at is not null))
);
-- one fallback default at most
create unique index appraisal_templates_one_default on public.appraisal_templates ((true)) where is_default;
create trigger appraisal_templates_touch before update on public.appraisal_templates for each row execute function public.touch_updated();
alter table public.appraisal_templates enable row level security;
create policy appraisal_templates_agent_select on public.appraisal_templates for select to authenticated using (public.is_agent());
revoke all on table public.appraisal_templates from public, anon, authenticated;
grant select on table public.appraisal_templates to authenticated;
grant all on table public.appraisal_templates to service_role;

-- a template's set-up, set-up only: the keys a template may hold (the same as APPR.TPL_KEYS), a header from the library only (never an
-- upload, which belongs to one appraisal), and the mockup listing and reviews as switches only (never photos, facts or wording). The
-- campaign length and Tim's own sentence on how he'd sell it are asked on every appraisal, so a template never holds them. Inside
-- prep, words, order and off only the known keys survive (a recommendation's what, why, cost, who and tag; the wording's keys; the
-- known blocks; the blocks that can be switched off), the same as APPR.templateClean.
create function public.appraisal_template_clean(p jsonb) returns jsonb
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
     where jsonb_typeof(a.v) = 'string' and a.v #>> '{}' in ('letter', 'intro', 'heard', 'home', 'buyers', 'prep', 'price', 'sell', 'methods', 'plans', 'panel', 'reviews', 'closing');
    o := o || jsonb_build_object('order', h);
  end if;
  if jsonb_typeof(p->'off') = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into h from jsonb_each(p->'off') e where e.key in ('sell', 'methods', 'plans', 'panel');
    o := o || jsonb_build_object('off', h);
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

-- every template, the archived ones too when asked, the fallback default first, then by name
create function public.agent_appraisal_templates_list(p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select coalesce(jsonb_agg(to_jsonb(t) order by t.archived_at is not null, t.is_default desc, lower(t.name), t.created_at), '[]'::jsonb) into out
    from public.appraisal_templates t where coalesce(p_archived, false) or t.archived_at is null;
  return out;
end $$;
revoke all on function public.agent_appraisal_templates_list(boolean) from public, anon;
grant execute on function public.agent_appraisal_templates_list(boolean) to authenticated;

-- makes (p_id null) or changes a template. A null argument leaves that part as it is (a new template with no set-up starts blank, so it
-- writes with the built-in defaults). Refused: anyone but Tim; an archived template; a blank or long name; "as is", a fee or commission
-- anywhere in it. The suburbs are trimmed, blanks and repeats left out.
create function public.agent_appraisal_template_save(p_id uuid, p_name text, p_suburbs text[], p_setup jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t public.appraisal_templates; nm text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')); subs text[]; st jsonb; prob text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_setup is not null and jsonb_typeof(p_setup) <> 'object' then raise exception 'The set-up must be a set of choices'; end if;
  if length(coalesce(p_setup::text, '')) > 200000 then raise exception 'Too much to save at once'; end if;
  if p_suburbs is not null then
    select coalesce(array_agg(s order by n), '{}'::text[]) into subs from (
      select distinct on (lower(s)) s, n from (select btrim(regexp_replace(x, '\s+', ' ', 'g')) as s, n from unnest(p_suburbs) with ordinality as u(x, n)) a
       where coalesce(s, '') <> '' order by lower(s), n) b;
    if cardinality(subs) > 40 then raise exception 'A template can suit up to 40 suburbs'; end if;
    if exists (select 1 from unnest(subs) s where length(s) > 60) then raise exception 'A suburb name is too long'; end if;
  end if;
  st := case when p_setup is null then null else public.appraisal_template_clean(p_setup) end;
  if p_id is null then
    if nm = '' then raise exception 'Give the template a name'; end if;
  elsif p_name is not null and nm = '' then raise exception 'Give the template a name';
  end if;
  if length(nm) > 80 then raise exception 'Keep the name under 80 characters'; end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(nm, to_jsonb(coalesce(subs, '{}'::text[])), st));
  if prob <> '' then raise exception '%', prob; end if;
  if p_id is null then
    insert into public.appraisal_templates (name, suburbs, setup) values (nm, coalesce(subs, '{}'::text[]), coalesce(st, jsonb_build_object('v', 1))) returning * into t;
  else
    select * into t from public.appraisal_templates where id = p_id for update;
    if not found then raise exception 'Template not found'; end if;
    if t.archived_at is not null then raise exception 'This template is archived. Restore it to change it'; end if;
    update public.appraisal_templates set name = case when p_name is null then name else nm end, suburbs = coalesce(subs, suburbs), setup = coalesce(st, setup)
      where id = p_id returning * into t;
  end if;
  return to_jsonb(t);
end $$;
revoke all on function public.agent_appraisal_template_save(uuid, text, text[], jsonb) from public, anon;
grant execute on function public.agent_appraisal_template_save(uuid, text, text[], jsonb) to authenticated;

-- a copy of a template, named "Copy of ...", suiting no suburb until Tim sets them (so two never claim the same suburb by accident)
create function public.agent_appraisal_template_duplicate(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t public.appraisal_templates; n public.appraisal_templates;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.appraisal_templates where id = p_id;
  if not found then raise exception 'Template not found'; end if;
  insert into public.appraisal_templates (name, suburbs, setup) values (left('Copy of ' || t.name, 80), '{}'::text[], public.appraisal_template_clean(t.setup)) returning * into n;
  return to_jsonb(n);
end $$;
revoke all on function public.agent_appraisal_template_duplicate(uuid) from public, anon;
grant execute on function public.agent_appraisal_template_duplicate(uuid) to authenticated;

-- archives a template (p_archive true) or restores it (false). Nothing is ever deleted. The fallback default can't be archived until
-- another is the fallback.
create function public.agent_appraisal_template_archive(p_id uuid, p_archive boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t public.appraisal_templates;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.appraisal_templates where id = p_id for update;
  if not found then raise exception 'Template not found'; end if;
  if coalesce(p_archive, true) and t.is_default then raise exception 'This is the fallback template. Choose another as the fallback first'; end if;
  update public.appraisal_templates set archived_at = case when coalesce(p_archive, true) then coalesce(archived_at, now()) else null end where id = p_id returning * into t;
  return to_jsonb(t);
end $$;
revoke all on function public.agent_appraisal_template_archive(uuid, boolean) from public, anon;
grant execute on function public.agent_appraisal_template_archive(uuid, boolean) to authenticated;

-- the fallback default: the template suggested when no template suits the suburb. One at a time; never an archived one.
create function public.agent_appraisal_template_set_default(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t public.appraisal_templates;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.appraisal_templates where id = p_id for update;
  if not found then raise exception 'Template not found'; end if;
  if t.archived_at is not null then raise exception 'This template is archived. Restore it first'; end if;
  update public.appraisal_templates set is_default = false where is_default and id <> p_id;
  update public.appraisal_templates set is_default = true where id = p_id returning * into t;
  return to_jsonb(t);
end $$;
revoke all on function public.agent_appraisal_template_set_default(uuid) from public, anon;
grant execute on function public.agent_appraisal_template_set_default(uuid) to authenticated;

-- agent_appraisal_create, replaced with one more argument (p_template, default null): the 034 body word for word, plus with a template
-- the new appraisal's set-up is a copy of the template's set-up (cleaned), with which template it began from. An archived or missing
-- template is refused, and nothing is made.
drop function public.agent_appraisal_create(uuid, text, text, boolean);
create function public.agent_appraisal_create(p_property uuid, p_address text, p_kind text default 'standard', p_different boolean default false, p_template uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare pid uuid := p_property; addr text := trim(regexp_replace(coalesce(p_address, ''), '\s+', ' ', 'g'));
  k text := coalesce(nullif(trim(p_kind), ''), 'standard'); made boolean := false; aid uuid; prob text; dup text; likes jsonb;
  tset jsonb := jsonb_build_object('v', 1); tp public.appraisal_templates;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if k not in ('standard', 'bespoke') then raise exception 'Unknown kind of appraisal'; end if;
  if p_template is not null then
    select * into tp from public.appraisal_templates where id = p_template and archived_at is null;
    if not found then raise exception 'That template isn''t available. Choose another'; end if;
    tset := public.appraisal_template_clean(tp.setup) || jsonb_build_object('template', jsonb_build_object('id', tp.id, 'name', tp.name));
  end if;
  if pid is null then
    if length(addr) < 3 then raise exception 'Add the address'; end if;
    if length(addr) > 300 then raise exception 'That address is too long'; end if;
    if exists (select 1 from public.properties where lower(trim(regexp_replace(address, '\s+', ' ', 'g'))) = lower(addr)) then
      raise exception 'That address is already on file. Choose it from the list';
    end if;
    select jsonb_agg(jsonb_build_object('id', id, 'address', address) order by created_at) into likes from public.properties where public.appraisal_addr_same(address, addr);
    if likes is not null and not coalesce(p_different, false) then
      raise exception 'That address is already on file as "%". Choose it from the list, or choose "It''s a different property"', likes->0->>'address';
    end if;
  else
    select address into addr from public.properties where id = pid;
    if not found then raise exception 'Property not found'; end if;
    addr := trim(regexp_replace(coalesce(addr, ''), '\s+', ' ', 'g'));
  end if;
  prob := public.appraisal_wording_problem(to_jsonb(addr));
  if prob <> '' then raise exception '%', prob; end if;
  if pid is null then
    insert into public.properties (address) values (addr) returning id into pid;
    made := true;
  end if;
  insert into public.appraisal_views (property_id, address, title, kind, setup, status)
    values (pid, addr, case when addr = '' then 'Market appraisal' else addr || ': Market Appraisal' end, k, tset, 'draft')
    returning id into aid;
  if made and likes is not null then
    insert into public.property_events (property_id, actor, kind, detail)
      values (pid, coalesce(auth.jwt()->>'email', ''), 'filed_as_different', jsonb_build_object('address', addr, 'like', likes, 'appraisal_id', aid));
  end if;
  return jsonb_build_object('appraisal_id', aid, 'property_id', pid, 'created_property', made);
end $$;
revoke all on function public.agent_appraisal_create(uuid, text, text, boolean, uuid) from public, anon;
grant execute on function public.agent_appraisal_create(uuid, text, text, boolean, uuid) to authenticated;

-- the three templates, from today's built-in defaults (onboarding/src/appraisal-core.js, APPR.TEMPLATE_SEEDS: generic wording only)
insert into public.appraisal_templates (name, suburbs, setup, is_default) values
  ('Pine Hill suburbs', array['Pine Hill', 'Liberton', 'Dalmore'], '{"v":1,"note":"Thank you for having me through your home, and for telling me what matters to you. This is my appraisal: where I think buyers will land, how I would sell it, and the marketing I would suggest.\n\nAny questions at all, {{reach}}.","priceWording":"How buyers set the price. Buyers stack up like a pyramid: many at the base, fewer at each level, and at the top the one buyer who wants your home more than anyone else. That buyer only reaches their best price while the buyers beneath them are still in the running. My job is to keep every genuine buyer in contention, so competition does the lifting. The range above is where I expect the market to land today. It is a guide, not a ceiling, and nothing pleases me more than proving it wrong.","method":"deadline","basis":"comparables","header":"claude","reviews":{"on":false},"home":{"on":false},"prep":[],"order":["letter","intro","heard","home","buyers","prep","price","sell","methods","plans","panel","reviews","closing"],"off":{},"plansOff":[],"words":{"price":"The price opinion","sell":"Recommended marketing method","methods":"Every way to sell, explained","methodsBlurb":"Whichever way you choose, you should know how each one works. The recommended method is marked.","plans":"Marketing plans","panelTitle":"Tim is not like other agents","panel":["Interview as many agents as you like: Tim stands head and shoulders above the rest for his personal service, his strength as a negotiator, and his knack for winning almost anyone over."],"closing":""},"dalmore":true}'::jsonb, false),
  ('Rest of Dunedin', '{}'::text[], '{"v":1,"note":"Thank you for having me through your home, and for telling me what matters to you. This is my appraisal: where I think buyers will land, how I would sell it, and the marketing I would suggest.\n\nAny questions at all, {{reach}}.","priceWording":"How buyers set the price. Buyers stack up like a pyramid: many at the base, fewer at each level, and at the top the one buyer who wants your home more than anyone else. That buyer only reaches their best price while the buyers beneath them are still in the running. My job is to keep every genuine buyer in contention, so competition does the lifting. The range above is where I expect the market to land today. It is a guide, not a ceiling, and nothing pleases me more than proving it wrong.","method":"deadline","basis":"comparables","header":"claude","reviews":{"on":false},"home":{"on":false},"prep":[],"order":["letter","intro","heard","home","buyers","prep","price","sell","methods","plans","panel","reviews","closing"],"off":{},"plansOff":[],"words":{"price":"The price opinion","sell":"Recommended marketing method","methods":"Every way to sell, explained","methodsBlurb":"Whichever way you choose, you should know how each one works. The recommended method is marked.","plans":"Marketing plans","panelTitle":"Tim is not like other agents","panel":["Interview as many agents as you like: Tim stands head and shoulders above the rest for his personal service, his strength as a negotiator, and his knack for winning almost anyone over."],"closing":""},"dalmore":true}'::jsonb, true),
  ('Bespoke', '{}'::text[], '{"v":1,"note":"Thank you for having me through your home, and for telling me what matters to you. This is my appraisal: where I think buyers will land, how I would sell it, and the marketing I would suggest.\n\nAny questions at all, {{reach}}.","priceWording":"How buyers set the price. Buyers stack up like a pyramid: many at the base, fewer at each level, and at the top the one buyer who wants your home more than anyone else. That buyer only reaches their best price while the buyers beneath them are still in the running. My job is to keep every genuine buyer in contention, so competition does the lifting. The range above is where I expect the market to land today. It is a guide, not a ceiling, and nothing pleases me more than proving it wrong.","method":"deadline","basis":"comparables","header":"claude","reviews":{"on":true},"home":{"on":true},"prep":[],"order":["letter","intro","heard","home","buyers","prep","price","sell","methods","plans","panel","reviews","closing"],"off":{},"plansOff":[],"words":{"price":"The price opinion","sell":"Recommended marketing method","methods":"Every way to sell, explained","methodsBlurb":"Whichever way you choose, you should know how each one works. The recommended method is marked.","plans":"Marketing plans","panelTitle":"Tim is not like other agents","panel":["Interview as many agents as you like: Tim stands head and shoulders above the rest for his personal service, his strength as a negotiator, and his knack for winning almost anyone over."],"closing":""},"dalmore":true}'::jsonb, false);
