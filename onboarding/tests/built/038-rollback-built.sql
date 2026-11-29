-- Rollback test for migration 038 (comparison drafts, Tim's About and contact, the public images bucket, "Send a message"). Run with
-- onboarding/tests/site-profile-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: lower case reads as expected; a
-- line in CAPITALS means something was wrong. Needs 036 and its stand-ins (tests/appraisal-home-standin.sql says how they are built).
-- Self-contained: it makes every row it needs (invented data only). The agent is the first row of public.agents.
do $t$
declare out text := ''; x text; n int; j jsonb; r record;
  pid uuid; aid uuid; cid uuid; other uuid; m1 uuid; i int;
  drafts_before text; views_before text; pols_before text; buckets_before text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  vendor text := json_build_object('email', 'rb-vendor@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  vendor2 text := json_build_object('email', 'rb-other@example.com', 'sub', '44444444-4444-4444-4444-444444444444', 'role', 'authenticated')::text;
begin
  insert into public.properties (address) values ('RB 8 Site Road, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections, fields) values (pid, 'RB appraisal', 'RB 8 Site Road, Rbvale', 'draft', '{"v":1}', '[]', '{}') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections, fields) values (pid, 'RB other', 'RB 8 Site Road, Rbvale', 'draft', '{"v":1}', '[]', '{}') returning id into other;
  insert into public.appraisal_comps (appraisal_id, address, status) values (aid, 'RB 10 Site Road', 'sold') returning id into cid;
  select string_agg(to_jsonb(d)::text, '|' order by id) into drafts_before from public.appraisal_drafts d;
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into pols_before from pg_policies where schemaname = 'storage' and tablename = 'objects';
  select string_agg(to_jsonb(b)::text, '|' order by id) into buckets_before from storage.buckets b;

  alter table public.appraisal_drafts drop constraint if exists appraisal_drafts_part_check;
alter table public.appraisal_drafts add constraint appraisal_drafts_part_check check (part in ('ad', 'heard', 'buyers', 'compare'));
create or replace function public.appraisal_draft_save(p_appraisal uuid, p_part text, p_result jsonb, p_inputs jsonb, p_model text, p_actor text) returns uuid
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; rid uuid; inp jsonb := coalesce(p_inputs, '{}'::jsonb);
begin
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if not (coalesce(a.setup, '{}'::jsonb) ? 'v') then raise exception 'This appraisal was loaded by hand, so it has no sections to draft'; end if;
  if p_part is null or p_part not in ('ad', 'heard', 'buyers', 'compare') then raise exception 'Not a part that is drafted'; end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'Not a draft'; end if;
  if jsonb_typeof(inp) <> 'object' or (inp ? 'questions' and jsonb_typeof(inp->'questions') <> 'array') or (inp ? 'facts' and jsonb_typeof(inp->'facts') <> 'array') then
    raise exception 'Not a list of what was sent';
  end if;
  if coalesce(inp->'questions', '[]'::jsonb) ? 'client_heart' then raise exception 'The client heart is never sent to the AI'; end if;
  if p_part = 'compare' and not exists (select 1 from public.appraisal_comps c where c.appraisal_id = p_appraisal and c.id::text = coalesce(inp->>'comp', '')) then
    raise exception 'That comparable is not on this appraisal';
  end if;
  insert into public.appraisal_drafts (appraisal_id, part, result, inputs, model, made_by)
    values (p_appraisal, p_part, p_result, inp, left(coalesce(p_model, ''), 100), left(coalesce(nullif(trim(p_actor), ''), 'agent'), 254))
    returning id into rid;
  return rid;
end $$;
revoke all on function public.appraisal_draft_save(uuid, text, jsonb, jsonb, text, text) from public, anon, authenticated;
grant execute on function public.appraisal_draft_save(uuid, text, jsonb, jsonb, text, text) to service_role;

create table public.site_profile (
  id boolean primary key default true check (id),
  name text not null default '' check (length(name) <= 80),
  licence text not null default '' check (length(licence) <= 160),
  phone text not null default '' check (length(phone) <= 30),
  email text not null default '' check (length(email) <= 254),
  photo_path text check (photo_path is null or (photo_path ~ '^profile/[A-Za-z0-9._-]{1,80}$')),
  about jsonb not null default '{}'::jsonb check (jsonb_typeof(about) = 'object' and length(about::text) <= 20000),
  channels jsonb not null default '[]'::jsonb check (jsonb_typeof(channels) = 'array' and jsonb_array_length(channels) <= 12),
  updated_by text,
  updated_at timestamptz not null default now()
);
insert into public.site_profile (id, name, phone, email, channels) values (true, 'Tim McGuire', '027 562 7207', 'tim@mcguire.co.nz',
  '[{"key":"call","on":true},{"key":"text","on":true},{"key":"email","on":true},{"key":"form","on":true},{"key":"whatsapp","on":false,"value":""},{"key":"messenger","on":false,"value":""},{"key":"discord","on":false,"value":""},{"key":"telegram","on":false,"value":""},{"key":"signal","on":false,"value":""}]'::jsonb)
on conflict (id) do nothing;
alter table public.site_profile enable row level security;
create policy site_profile_agent_read on public.site_profile for select to authenticated using (public.is_agent());
revoke all on public.site_profile from anon;
revoke insert, update, delete, truncate, trigger, references on public.site_profile from authenticated;

create function public.site_channel_value_ok(p_key text, p_value text) returns boolean language sql immutable set search_path = public as $$
  select case p_key
    when 'whatsapp' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'signal' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'messenger' then p_value ~ '^[A-Za-z0-9.]{3,50}$'
    when 'telegram' then p_value ~ '^[A-Za-z][A-Za-z0-9_]{4,31}$'
    when 'discord' then p_value ~ '^[A-Za-z0-9-]{2,32}$'
    else coalesce(p_value, '') = '' end
$$;
revoke all on function public.site_channel_value_ok(text, text) from public, anon, authenticated;

create function public.agent_site_profile_save(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare ch jsonb; seen text[] := '{}'; k text; v text; pic text := nullif(p->>'photo_path', ''); tab text; out_about jsonb := '{}'::jsonb; t jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if coalesce(p->>'email', '') <> '' and (p->>'email') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That email address does not look right'; end if;
  if coalesce(p->>'phone', '') <> '' and (p->>'phone') !~ '^\+?[0-9 ()-]{6,30}$' then raise exception 'That phone number does not look right'; end if;
  if jsonb_typeof(coalesce(p->'channels', '[]'::jsonb)) <> 'array' then raise exception 'Not a list of ways to reach you'; end if;
  for ch in select value from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) loop
    k := ch->>'key'; v := btrim(coalesce(ch->>'value', ''));
    if k is null or k not in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal') then raise exception 'Not a way to reach you: %', coalesce(k, ''); end if;
    if k = any (seen) then raise exception 'Each way to reach you once'; end if;
    seen := seen || k;
    if k in ('whatsapp', 'messenger', 'discord', 'telegram', 'signal') and v <> '' and not public.site_channel_value_ok(k, v) then raise exception 'That % detail does not look right', k; end if;
  end loop;
  foreach tab in array array['tim', 'agency'] loop
    t := coalesce(p->'about'->tab, '{}'::jsonb);
    if jsonb_typeof(t) <> 'object' then raise exception 'Not an About section'; end if;
    if coalesce(t->>'image_path', '') <> '' and (t->>'image_path') !~ '^about/[A-Za-z0-9._-]{1,80}$' then raise exception 'That About image is not in its folder'; end if;
    out_about := out_about || jsonb_build_object(tab, jsonb_build_object('heading', left(btrim(coalesce(t->>'heading', '')), 120), 'body', left(btrim(coalesce(t->>'body', '')), 6000), 'image_path', nullif(t->>'image_path', '')));
  end loop;
  update public.site_profile set name = left(btrim(coalesce(p->>'name', '')), 80), licence = left(btrim(coalesce(p->>'licence', '')), 160), phone = left(btrim(coalesce(p->>'phone', '')), 30),
    email = left(btrim(coalesce(p->>'email', '')), 254), photo_path = pic, about = out_about,
    channels = (select coalesce(jsonb_agg(jsonb_build_object('key', e->>'key', 'on', coalesce((e->>'on')::boolean, false), 'value', btrim(coalesce(e->>'value', ''))) order by o), '[]'::jsonb)
                from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) with ordinality as x(e, o)),
    updated_by = coalesce(auth.jwt()->>'email', 'agent'), updated_at = now()
  where id;
  return (select to_jsonb(s) - 'updated_by' from public.site_profile s where id);
end $$;
revoke all on function public.agent_site_profile_save(jsonb) from public, anon;
grant execute on function public.agent_site_profile_save(jsonb) to authenticated;

create function public.site_profile_public() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('name', s.name, 'licence', s.licence,
    'phone', case when exists (select 1 from jsonb_array_elements(s.channels) c where c->>'key' in ('call', 'text') and coalesce((c->>'on')::boolean, false)) then s.phone else '' end,
    'email', case when exists (select 1 from jsonb_array_elements(s.channels) c where c->>'key' = 'email' and coalesce((c->>'on')::boolean, false)) then s.email else '' end,
    'photo_path', s.photo_path, 'about', s.about,
    'channels', coalesce((select jsonb_agg(jsonb_build_object('key', e->>'key', 'value', coalesce(e->>'value', '')) order by o) from jsonb_array_elements(s.channels) with ordinality as x(e, o)
      where coalesce((e->>'on')::boolean, false)
        and case e->>'key' when 'call' then s.phone <> '' when 'text' then s.phone <> '' when 'email' then s.email <> '' when 'form' then true
          else coalesce(e->>'value', '') <> '' and public.site_channel_value_ok(e->>'key', e->>'value') end), '[]'::jsonb))
  from public.site_profile s where s.id
$$;
revoke all on function public.site_profile_public() from public;
grant execute on function public.site_profile_public() to anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('site-public', 'site-public', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
create policy site_public_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'site-public' and public.is_agent()
  and (storage.foldername(name))[1] = any (array['profile', 'about']));
create policy site_public_agent_update on storage.objects for update to authenticated using (bucket_id = 'site-public' and public.is_agent())
  with check (bucket_id = 'site-public' and public.is_agent() and (storage.foldername(name))[1] = any (array['profile', 'about']));
create policy site_public_agent_remove on storage.objects for delete to authenticated using (bucket_id = 'site-public' and public.is_agent());
create policy site_public_agent_read on storage.objects for select to authenticated using (bucket_id = 'site-public' and public.is_agent()
  and (storage.foldername(name))[1] = any (array['profile', 'about']));

create table public.contact_messages (
  id uuid primary key default gen_random_uuid(),
  from_email text not null check (length(from_email) between 3 and 254),
  name text not null check (length(btrim(name)) between 1 and 80),
  phone text not null default '' check (length(phone) <= 30),
  preferred text not null default 'email' check (preferred in ('call', 'text', 'email')),
  message text not null check (length(btrim(message)) between 1 and 1000),
  appraisal_id uuid references public.appraisal_views(id) on delete set null,
  page text not null default '' check (length(page) <= 200),
  sent_at timestamptz not null default now(),
  emailed_at timestamptz,
  done_at timestamptz,
  done_by text
);
create index contact_messages_from_idx on public.contact_messages (lower(from_email), sent_at);
alter table public.contact_messages enable row level security;
create policy contact_messages_agent_read on public.contact_messages for select to authenticated using (public.is_agent());
revoke all on public.contact_messages from anon;
revoke insert, update, delete, truncate, trigger, references on public.contact_messages from authenticated;

create function public.contact_send(p_name text, p_phone text, p_message text, p_preferred text, p_appraisal uuid, p_page text) returns uuid
language plpgsql security definer set search_path = public as $$
declare me text := lower(coalesce(auth.jwt()->>'email', '')); rid uuid;
begin
  if me = '' then raise exception 'Sign in to send a message'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 1 and 80 then raise exception 'Add your name (up to 80 letters)'; end if;
  if length(btrim(coalesce(p_message, ''))) not between 1 and 1000 then raise exception 'Write your message (up to 1,000 letters)'; end if;
  if coalesce(p_phone, '') <> '' and p_phone !~ '^\+?[0-9 ()-]{6,30}$' then raise exception 'That phone number does not look right'; end if;
  if coalesce(p_preferred, 'email') not in ('call', 'text', 'email') then raise exception 'Choose how Tim should reply'; end if;
  perform pg_advisory_xact_lock(hashtext('contact_send:' || me));
  if (select count(*) from public.contact_messages m where lower(m.from_email) = me and m.sent_at > now() - interval '24 hours') >= 5 then
    raise exception 'You have sent five messages today. Please call or text Tim instead';
  end if;
  insert into public.contact_messages (from_email, name, phone, preferred, message, appraisal_id, page)
    values (me, btrim(p_name), btrim(coalesce(p_phone, '')), coalesce(p_preferred, 'email'), btrim(p_message),
      case when p_appraisal is not null and exists (select 1 from public.appraisal_views v where v.id = p_appraisal) then p_appraisal end, left(coalesce(p_page, ''), 200))
    returning id into rid;
  return rid;
end $$;
revoke all on function public.contact_send(text, text, text, text, uuid, text) from public, anon;
grant execute on function public.contact_send(text, text, text, text, uuid, text) to authenticated;

create function public.agent_contact_done(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.contact_messages set done_at = now(), done_by = coalesce(auth.jwt()->>'email', 'agent') where id = p_id and done_at is null;
end $$;
revoke all on function public.agent_contact_done(uuid) from public, anon;
grant execute on function public.agent_contact_done(uuid) to authenticated;

create function public.contact_mark_emailed(p_id uuid, p_from text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.contact_messages;
begin
  update public.contact_messages set emailed_at = now() where id = p_id and emailed_at is null and lower(from_email) = lower(coalesce(p_from, '')) returning * into r;
  if not found then return null; end if;
  return to_jsonb(r) || jsonb_build_object('tim_email', (select nullif(s.email, '') from public.site_profile s where s.id));
end $$;
revoke all on function public.contact_mark_emailed(uuid, text) from public, anon, authenticated;
grant execute on function public.contact_mark_emailed(uuid, text) to service_role;

  -- nothing already there changed
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN EXISTING APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged; '; end if;
  select string_agg(to_jsonb(d)::text, '|' order by id) into x from public.appraisal_drafts d;
  if x is distinct from drafts_before then out := out || 'AN EXISTING DRAFT CHANGED; '; else out := out || 'drafts unchanged; '; end if;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into x from pg_policies where schemaname = 'storage' and tablename = 'objects'
    and policyname not in ('site_public_agent_add', 'site_public_agent_update', 'site_public_agent_remove', 'site_public_agent_read');
  if x is distinct from pols_before then out := out || 'AN EXISTING STORAGE POLICY CHANGED; '; else out := out || 'storage policies: only added; '; end if;
  select string_agg(to_jsonb(b)::text, '|' order by id) into x from storage.buckets b where id <> 'site-public';
  if x is distinct from buckets_before then out := out || 'AN EXISTING BUCKET CHANGED; '; else out := out || 'buckets unchanged; '; end if;
  select public::text || '|' || file_size_limit || '|' || array_to_string(allowed_mime_types, ',') into x from storage.buckets where id = 'site-public';
  if x is distinct from 'true|2097152|image/jpeg,image/png,image/webp' then out := out || 'THE PUBLIC BUCKET IS NOT AS WRITTEN: ' || coalesce(x, 'none') || '; '; else out := out || 'site-public: public read, 2 MB, photos only; '; end if;

  -- shape: Row Level Security and privileges
  for r in select t from unnest(array['site_profile', 'contact_messages']) t loop
    select relrowsecurity::text into x from pg_class where oid = ('public.' || r.t)::regclass;
    if x <> 'true' then out := out || 'ROW LEVEL SECURITY IS OFF ON ' || upper(r.t) || '; '; end if;
    if has_table_privilege('anon', 'public.' || r.t, 'select') then out := out || 'ANON CAN READ ' || upper(r.t) || '; '; end if;
    if has_table_privilege('authenticated', 'public.' || r.t, 'insert') or has_table_privilege('authenticated', 'public.' || r.t, 'update') or has_table_privilege('authenticated', 'public.' || r.t, 'delete') then out := out || 'SIGNED-IN USERS CAN WRITE ' || upper(r.t) || '; '; end if;
  end loop;
  if has_function_privilege('anon', 'public.site_profile_public()', 'execute') and has_function_privilege('authenticated', 'public.site_profile_public()', 'execute') then out := out || 'public profile: anyone; '; else out := out || 'THE PUBLIC PROFILE IS NOT READABLE BY EVERYONE; '; end if;
  if has_function_privilege('anon', 'public.contact_send(text,text,text,text,uuid,text)', 'execute') then out := out || 'ANON CAN SEND A MESSAGE; '; end if;
  if has_function_privilege('authenticated', 'public.contact_mark_emailed(uuid,text)', 'execute') or has_function_privilege('anon', 'public.contact_mark_emailed(uuid,text)', 'execute') then out := out || 'MARK EMAILED IS OPEN; '; else out := out || 'mark emailed: service role only; '; end if;

  -- the seed: the phone and email the vendor pages use; no About and no picture yet
  j := public.site_profile_public();
  if j->>'phone' = '027 562 7207' and j->>'email' = 'tim@mcguire.co.nz' and j->>'photo_path' is null and (select count(*) from jsonb_array_elements(j->'channels')) = 4 then out := out || 'seed: phone, email, call, text, email and the form; '; else out := out || 'THE SEED IS WRONG: ' || j::text || '; '; end if;

  -- comparison drafts (service role, as doc-prefill saves them)
  begin perform public.appraisal_draft_save(aid, 'compare', '{"text":"x"}', jsonb_build_object('comp', cid::text, 'facts', '[]'::jsonb), 'claude-sonnet', 'agent'); out := out || 'compare draft: saved; '; exception when others then out := out || 'A COMPARE DRAFT WAS REFUSED: ' || sqlerrm || '; '; end;
  begin perform public.appraisal_draft_save(other, 'compare', '{"text":"x"}', jsonb_build_object('comp', cid::text), 'claude-sonnet', 'agent'); out := out || 'A COMPARE DRAFT FOR ANOTHER APPRAISAL''S COMPARABLE WAS SAVED; '; exception when others then out := out || 'another appraisal''s comparable: refused; '; end;
  begin perform public.appraisal_draft_save(aid, 'compare', '{"text":"x"}', jsonb_build_object('comp', cid::text, 'questions', '["client_heart"]'::jsonb), 'claude-sonnet', 'agent'); out := out || 'THE CLIENT HEART WAS SENT; '; exception when others then out := out || 'client heart: refused; '; end;
  begin perform public.appraisal_draft_save(aid, 'poem', '{}', '{}', 'm', 'agent'); out := out || 'ANY PART WAS SAVED; '; exception when others then out := out || 'unknown part: refused; '; end;
  begin insert into public.appraisal_drafts (appraisal_id, part, result, model, made_by) values (aid, 'other', '{}', 'm', 'a'); out := out || 'THE PART CHECK IS OFF; '; exception when others then out := out || 'part check: on; '; end;

  if (select prosrc from pg_proc where oid = 'public.contact_send(text,text,text,text,uuid,text)'::regprocedure) ~ 'pg_advisory_xact_lock\(hashtext\(''contact_send:'' \|\| me\)\)' then out := out || 'five a day: one sender at a time (lock); '; else out := out || 'CONTACT_SEND TAKES NO LOCK; '; end if;

  -- Tim's picture files: as Tim (through the Storage API, which turns storage.allow_delete_query on), a delete and a replace really
  -- remove the row. Without his read rule a delete finds no row and says nothing, which is how old pictures were being left behind.
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true); perform set_config('storage.allow_delete_query', 'true', true);
  insert into storage.objects (bucket_id, name) values ('site-public', 'profile/rb-old.jpg'), ('site-public', 'about/rb-old.jpg'), ('site-public', 'profile/rb-keep.jpg');
  select count(*) into n from storage.objects where bucket_id = 'site-public'; out := out || 'agent sees ' || n || ' picture rows; ';
  begin
    execute 'reset role'; execute 'drop policy site_public_agent_read on storage.objects';
    execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
    delete from storage.objects where bucket_id = 'site-public' and name = 'profile/rb-old.jpg'; get diagnostics n = row_count;
    raise exception 'undo %', n;
  exception when others then out := out || 'without the read rule a delete removes ' || coalesce(substring(sqlerrm from 'undo (\d+)'), sqlerrm) || '; '; end;
  delete from storage.objects where bucket_id = 'site-public' and name = 'profile/rb-old.jpg'; get diagnostics n = row_count; out := out || 'remove picture: ' || n || ' row; ';
  insert into storage.objects (bucket_id, name) values ('site-public', 'about/rb-new.jpg');
  delete from storage.objects where bucket_id = 'site-public' and name = 'about/rb-old.jpg'; get diagnostics n = row_count; out := out || 'replace About image: old ' || n || ' row removed; ';
  update storage.objects set metadata = '{"v":2}' where bucket_id = 'site-public' and name = 'profile/rb-keep.jpg'; get diagnostics n = row_count; out := out || 'overwrite in place: ' || n || ' row; ';
  execute 'reset role';
  select string_agg(name, ',' order by name) into x from storage.objects where bucket_id = 'site-public';
  if x is distinct from 'about/rb-new.jpg,profile/rb-keep.jpg' then out := out || 'THE OLD FILES ARE STILL THERE: ' || coalesce(x, 'none') || '; '; else out := out || 'left: only the new files; '; end if;
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from storage.objects where bucket_id = 'site-public'; if n <> 0 then out := out || 'A VENDOR LISTS TIM''S FILES; '; else out := out || 'vendor lists none; '; end if;
  delete from storage.objects where bucket_id = 'site-public'; get diagnostics n = row_count; if n <> 0 then out := out || 'A VENDOR DELETED TIM''S FILES; '; else out := out || 'vendor delete: none; '; end if;
  begin insert into storage.objects (bucket_id, name) values ('site-public', 'profile/rb-vendor.jpg'); out := out || 'A VENDOR UPLOADED A PICTURE; '; exception when others then out := out || 'vendor upload: refused; '; end;
  execute 'reset role';
  execute 'set local role anon'; perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  select count(*) into n from storage.objects where bucket_id = 'site-public'; if n <> 0 then out := out || 'ANON LISTS TIM''S FILES; '; else out := out || 'anon lists none; '; end if;
  execute 'reset role';
  perform set_config('storage.allow_delete_query', 'false', true);

  -- Tim saves his profile; a vendor and anon can't
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  begin
    j := public.agent_site_profile_save('{"name":"Tim McGuire","licence":"Licensed salesperson, REAA 2008","phone":"027 562 7207","email":"tim@example.test","photo_path":"profile/rb.jpg",
      "about":{"tim":{"heading":"About Tim","body":"Invented words.","image_path":"about/rb-tim.jpg"},"agency":{"heading":"","body":""}},
      "channels":[{"key":"call","on":true},{"key":"form","on":true},{"key":"whatsapp","on":true,"value":"+64 27 000 0000"},{"key":"telegram","on":false,"value":""},{"key":"text","on":false}]}');
    out := out || 'agent save: ' || (j->>'email') || '; ';
  exception when others then out := out || 'THE AGENT COULD NOT SAVE: ' || sqlerrm || '; '; end;
  select string_agg(e->>'key', ',') into x from jsonb_array_elements(public.site_profile_public()->'channels') e;
  if x is distinct from 'call,form,whatsapp' then out := out || 'THE PUBLIC CHANNELS ARE WRONG: ' || coalesce(x, 'none') || '; '; else out := out || 'public channels: only those on and complete, in order; '; end if;
  -- off means off: Email isn't on, so no email; Call is on, so the phone shows; with Call and Text off, no phone either
  j := public.site_profile_public();
  if j->>'email' = '' and j->>'phone' = '027 562 7207' then out := out || 'public: phone with Call on, no email with Email off; '; else out := out || 'THE PUBLIC PHONE OR EMAIL IGNORES THE SWITCHES: ' || (j->>'phone') || ' ' || (j->>'email') || '; '; end if;
  perform public.agent_site_profile_save('{"name":"Tim McGuire","phone":"027 562 7207","email":"tim@example.test","channels":[{"key":"call","on":false},{"key":"text","on":false},{"key":"email","on":true},{"key":"form","on":true}]}');
  j := public.site_profile_public();
  if j->>'phone' = '' and j->>'email' = 'tim@example.test' then out := out || 'public: no phone with Call and Text off, email with Email on; '; else out := out || 'THE PUBLIC PHONE SHOWS WITH CALL AND TEXT OFF: ' || (j->>'phone') || ' ' || (j->>'email') || '; '; end if;
  begin perform public.agent_site_profile_save('{"channels":[{"key":"whatsapp","on":true,"value":"https://evil.example"}]}'); out := out || 'A BAD WHATSAPP NUMBER WAS KEPT; '; exception when others then out := out || 'bad channel value: refused; '; end;
  begin perform public.agent_site_profile_save('{"channels":[{"key":"myspace","on":true}]}'); out := out || 'AN UNKNOWN CHANNEL WAS KEPT; '; exception when others then out := out || 'unknown channel: refused; '; end;
  begin perform public.agent_site_profile_save('{"photo_path":"appraisals/x.jpg"}'); out := out || 'A PICTURE OUTSIDE ITS FOLDER WAS KEPT; '; exception when others then out := out || 'picture folder: checked; '; end;
  begin perform public.agent_site_profile_save('{"email":"not an email"}'); out := out || 'A BAD EMAIL WAS KEPT; '; exception when others then out := out || 'bad email: refused; '; end;
  execute 'reset role';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  begin perform public.agent_site_profile_save('{"name":"Hacked"}'); out := out || 'A VENDOR CHANGED THE PROFILE; '; exception when others then out := out || 'vendor save: refused; '; end;
  select count(*) into n from public.site_profile; if n <> 0 then out := out || 'A VENDOR READS THE PROFILE TABLE; '; end if;
  if (public.site_profile_public()->>'name') = 'Tim McGuire' then out := out || 'vendor reads the public profile; '; end if;

  -- a vendor sends messages: their own email, bounded, five a day
  begin m1 := public.contact_send('Robin', '021 000 000', 'Hello Tim, a question about the campaign.', 'text', aid, 'appraisals/x');
    out := out || 'vendor message: sent; ';
  exception when others then out := out || 'A VENDOR COULD NOT SEND: ' || sqlerrm || '; '; end;
  begin perform public.contact_send('', '', 'x', 'email', null, ''); out := out || 'A NAMELESS MESSAGE WAS SENT; '; exception when others then out := out || 'no name: refused; '; end;
  begin perform public.contact_send('Robin', '', repeat('x', 1001), 'email', null, ''); out := out || 'A TOO-LONG MESSAGE WAS SENT; '; exception when others then out := out || 'too long: refused; '; end;
  begin perform public.contact_send('Robin', 'call me maybe', 'x', 'email', null, ''); out := out || 'A BAD PHONE WAS KEPT; '; exception when others then out := out || 'bad phone: refused; '; end;
  for i in 1..4 loop perform public.contact_send('Robin', '', 'Message ' || i, 'email', null, ''); end loop;
  begin perform public.contact_send('Robin', '', 'Sixth', 'email', null, ''); out := out || 'A SIXTH MESSAGE IN A DAY WAS SENT; '; exception when others then out := out || 'sixth in a day: refused; '; end;
  select count(*) into n from public.contact_messages; if n <> 0 then out := out || 'A VENDOR READS MESSAGES; '; end if;
  begin perform public.agent_contact_done(m1); out := out || 'A VENDOR MARKED A MESSAGE DONE; '; exception when others then out := out || 'vendor done: refused; '; end;
  begin insert into public.contact_messages (from_email, name, message) values ('x@example.com', 'x', 'x'); out := out || 'A VENDOR INSERTED DIRECTLY; '; exception when others then out := out || 'direct insert: refused; '; end;
  execute 'reset role';
  select from_email into x from public.contact_messages where id = m1; out := out || 'from their own sign-in: ' || coalesce(x, 'nobody') || '; ';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor2, true);
  begin perform public.contact_send('Sam', '', 'Another person, their own five.', 'email', null, ''); out := out || 'another person: sent; '; exception when others then out := out || 'ANOTHER PERSON WAS BLOCKED BY SOMEONE ELSE''S LIMIT; '; end;
  execute 'reset role';
  begin execute 'set local role anon'; perform set_config('request.jwt.claims', '{"role":"anon"}', true); perform public.contact_send('Anon', '', 'x', 'email', null, ''); out := out || 'ANON SENT A MESSAGE; '; exception when others then out := out || 'anon send: refused; '; end;
  execute 'reset role';

  -- notify takes each message once, and only for its own sender
  j := public.contact_mark_emailed(m1, 'someone-else@example.com'); if j is not null then out := out || 'MARKED FOR ANOTHER SENDER; '; end if;
  j := public.contact_mark_emailed(m1, 'rb-vendor@example.com'); if j is null then out := out || 'NOT MARKED FOR ITS SENDER; '; else out := out || 'emailed once: ' || (j->>'name') || ', to ' || coalesce(j->>'tim_email', 'TIM_EMAIL') || '; '; end if;
  j := public.contact_mark_emailed(m1, 'rb-vendor@example.com'); if j is not null then out := out || 'EMAILED TWICE; '; else out := out || 'second time: nothing; '; end if;

  -- Tim reads and marks done
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  select count(*) into n from public.contact_messages; out := out || 'agent reads ' || n || ' messages; ';
  perform public.agent_contact_done(m1); select count(*) into n from public.contact_messages where done_at is not null; out := out || 'done: ' || n || '; ';
  execute 'reset role';

  if out ~* 'null value in column|violates foreign key|does not exist|syntax error|ambiguous' then out := out || 'A FIXTURE DID NOT MATCH THE SCHEMA; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
