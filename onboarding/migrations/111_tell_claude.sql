-- 111 (holding number): Tell Claude, the real one (Tim's card "Build it, test first", 6:16pm NZDT 26 December 2026, and "Yes, approve it once",
-- 9:09am NZDT 28 December 2026). NOT applied. The brief: TELL-CLAUDE-PLAN.md. Undo: 111_tell_claude_undo.sql.
--
-- WHAT IT IS
--   Claude, in Tim's own Claude account, may add things for him, read an open lead's basics back, and undo what it added itself. It can never send,
--   sign, lock, remove, replace or open the rest of the portal: those wait here as a line for Tim's own yes, given on the portal, signed in.
--
-- THE TWO DOORS, NEVER MIXED
--   agent_claude_... are Tim's: each checks is_agent() (so his sign-in code), and only they lock a Diary entry, change, or remove anything. They do it
--     through the portal's own functions (agent_diary_add, agent_contact_method, agent_lead_step), which check him again.
--   claude_pass_... and claude_do are the connection's: only the service role (the tell-claude function) can call them. They know the connection by the
--     print (sha256) of its pass; no pass is ever stored. is_agent() is not changed, and answers no all the way through claude_do: the writer there is
--     named "Claude", never Tim, and nothing says the code was given.
--
-- THE CONNECTION. Approving one needs the code (aal2) whether or not is_agent() would ask for it. One is on at a time. A code works once, for five
--   minutes, with PKCE. A pass lasts an hour, its renewal changes every time, and a renewal used again later than two minutes after ends the connection
--   (two minutes, because an answer can be lost on the way and Claude then asks again). Turn off ends every pass at once.
--
-- THE RECORD. claude_filings says what was filed, about whom, and what was made. A note IS its filing (there is no other copy), so Undo is a change of
--   state. It keeps no foreign keys: who and where are tags, as a Diary entry's are, read through diary_tags_clean, which follows a person, home or lead
--   that was joined into another (097). So the doubles join needs no change and is never stopped by one.
--
-- AN EMAIL FROM CLAUDE is always kept as found, not given. An email marked given can open that person's own answers to whoever signs in with it
--   (qa_mine), so only Tim says it was given, on their page. A phone number opens nothing, and is kept as given.
--
-- DO NOT CONTACT. 107 looks at LockedOn's marks when Tim adds a number or an email, and only for him (its trigger asks is_agent()). Claude's adds go
--   through the same look, by claude_mark_look. Who may be contacted is the portal's own answer (105's agent_person_reach), never a second rule here.
--
-- UNDO NEVER THROWS AWAY WHAT CAME LATER. A lead is closed again only while it, and a person made for it, are exactly as Claude left them.
--
-- THREE LIVE FUNCTIONS are split, word for word: agent_lead_create, agent_lead_person and agent_person_reach keep their name, their grants and their
--   check, and hand the work to lead_create_do, lead_person_do and person_reach_do, which nobody can call from outside. The split is made from the live text and stops if that text is not the one
--   it was written for.

create table public.claude_connections (
  id uuid primary key default gen_random_uuid(),
  asked_at timestamptz not null default now(),
  approved_by text not null,
  on_at timestamptz,          -- the code was swapped: it is connected
  last_used_at timestamptz,
  off_at timestamptz,
  off_why text check (off_why in ('tim', 'claude', 'replaced', 'reused')),
  hour_at timestamptz not null default now(), reads int not null default 0, writes int not null default 0,
  asked text[] not null default '{}'          -- the last who-is-it questions put to Claude, as prints: "somebody else" is only taken once one was asked
);
create unique index claude_connections_one_on on public.claude_connections ((true)) where on_at is not null and off_at is null;

create table public.claude_passes (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.claude_connections(id),
  kind text not null check (kind in ('code', 'access', 'renew')),
  print text not null unique check (print ~ '^[0-9a-f]{64}$'),
  made_at timestamptz not null default now(),
  ends_at timestamptz,        -- none for a renewal: connected until he turns it off
  used_at timestamptz,
  redirect text, challenge text
);
create index claude_passes_connection on public.claude_passes (connection_id);

create table public.claude_filings (
  id uuid primary key default gen_random_uuid(),
  at timestamptz not null default clock_timestamp(),
  kind text not null check (kind in ('note', 'contact', 'step', 'lead', 'entry', 'ask')),
  state text not null check (state in ('in', 'waiting', 'undone', 'done', 'no')),
  words text not null default '',
  tags jsonb not null default '[]'::jsonb,
  detail jsonb not null default '{}'::jsonb,
  made jsonb not null default '{}'::jsonb,     -- what it made: ids as text, never a pointer the joins would trip on
  seen text, seen_off text, seen_lead text,    -- a lead's prints (claude_seen): as Claude left it; as Undo left it; and that without its person
  print text not null,                         -- the same thing said twice within ten minutes is one filing
  settled_at timestamptz, settled_by text check (settled_by in ('tim', 'claude'))
);
create index claude_filings_at on public.claude_filings (at desc);
create index claude_filings_waiting on public.claude_filings (at) where state = 'waiting';
create index claude_filings_tags on public.claude_filings using gin (tags jsonb_path_ops);

alter table public.claude_connections enable row level security;
alter table public.claude_passes enable row level security;
alter table public.claude_filings enable row level security;
revoke all on public.claude_connections, public.claude_passes, public.claude_filings from public, anon, authenticated;

-- ------------------------------------------------------------------ the three live functions, split
do $split$
declare d text; r record;
begin
  for r in select * from (values
      ('agent_lead_person', 'lead_person_do', 'p_id uuid, p jsonb', 'p_id, p', 'public.agent_lead_person(uuid, jsonb)', 'f9586ec04d499dbae1cab9de9b7ef1f4'),
      ('agent_lead_create', 'lead_create_do', 'p jsonb', 'p', 'public.agent_lead_create(jsonb)', '6a5dcc536f8c654b4aedb98d62ed6166'),
      ('agent_person_reach', 'person_reach_do', 'p_contact uuid', 'p_contact', 'public.agent_person_reach(uuid)', '6af5c6b60a30976bd3469828eb064518')) v(was, inner_name, args, vals, sig, print) loop
    if (select md5(prosrc) from pg_proc where oid = r.sig::regprocedure) <> r.print then raise exception '% is not the text this was written for: look again before splitting it', r.was; end if;
    d := pg_get_functiondef(r.sig::regprocedure);
    if (length(d) - length(replace(d, E'  if not public.is_agent() then raise exception ''Agent only''; end if;\n', ''))) <> length(E'  if not public.is_agent() then raise exception ''Agent only''; end if;\n') then raise exception '% has more than one check, or none', r.was; end if;
    d := replace(d, E'  if not public.is_agent() then raise exception ''Agent only''; end if;\n', '');
    d := replace(d, 'FUNCTION public.' || r.was || '(', 'FUNCTION public.' || r.inner_name || '(');
    d := replace(d, 'public.agent_lead_person(', 'public.lead_person_do(');   -- lead_create_do goes to the inner one too
    execute d;
    execute format('revoke all on function public.%I(%s) from public, anon, authenticated', r.inner_name, case r.inner_name when 'lead_create_do' then 'jsonb' when 'person_reach_do' then 'uuid' else 'uuid, jsonb' end);
    execute format($f$create or replace function public.%I(%s) returns jsonb language plpgsql %s security definer set search_path to 'public' as $b$
begin   -- 111: the check stays here; the work is in %s, word for word
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return public.%I(%s);
end $b$ $f$, r.was, r.args, case r.was when 'agent_person_reach' then 'stable' else 'volatile' end, r.inner_name, r.inner_name, r.vals);
  end loop;
end $split$;

-- ------------------------------------------------------------------ small ones, nobody's to call
create function public.claude_print(p text) returns text language sql immutable set search_path to 'public' as $$ select encode(sha256(convert_to(coalesce(p, ''), 'UTF8')), 'hex') $$;

-- an email or a phone number, or a plain refusal. Plain characters only: Tim says yes to what he can read
create function public.claude_way(p_how text, p text) returns text language plpgsql immutable set search_path to 'public' as $$
declare v text := btrim(regexp_replace(coalesce(p, ''), U&'[[:cntrl:]\00A0\202F]', ' ', 'g'));
begin
  if p_how = 'email' then v := lower(v); if length(v) > 200 or v !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$' then raise exception 'That does not look like an email address'; end if;
  elsif v !~ '^\+?[0-9 ()./-]{6,30}$' or length(regexp_replace(v, '\D', '', 'g')) not between 7 and 15 then raise exception 'That does not look like a phone number'; end if;
  return v;
end $$;

-- a name or street without its macrons and accents, to compare: said aloud, Tāwhara and Tawhara are one name
create function public.claude_plain(p text) returns text language sql immutable set search_path to 'public' as $$ select regexp_replace(normalize(coalesce(p, ''), NFD), U&'[\0300-\036F]', '', 'g') $$;

-- a whole phone number's digits, without the 0 or 64 in front; nothing when that isn't a whole number
create function public.claude_digits(p text) returns text language sql immutable set search_path to 'public' as $$
  select case when length(regexp_replace(d, '^(64|0)', '')) >= 7 then regexp_replace(d, '^(64|0)', '') when length(d) >= 7 and d !~ '^0' then d else '' end from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') d) z $$;

-- where Claude may be sent back to: the one address its own documents give, and no other (the same one is in fn/tell_claude_core.ts)
create function public.claude_redirect_ok(p text) returns boolean language sql immutable set search_path to 'public' as $$ select coalesce(p = 'https://claude.ai/api/mcp/auth_callback', false) $$;

-- "lead:<id>" as a tag; the record it was joined into, when it was
create function public.claude_ref(p text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare k text := split_part(coalesce(p, ''), ':', 1); i uuid := public.diary_uuid(split_part(coalesce(p, ''), ':', 2)); t jsonb;
begin
  k := case k when 'home' then 'property' else k end;
  if k not in ('person', 'property', 'lead') or i is null then raise exception 'Look them up with find first, and use the ref it gives'; end if;
  t := public.diary_tags_clean(jsonb_build_array(jsonb_build_object('kind', k, 'id', i)))->0;
  if t->>'id' is null then raise exception 'That is not on the portal now. Look them up again'; end if;
  i := (t->>'id')::uuid;
  if k = 'person' and not exists (select 1 from public.crm_contacts where id = i and archived_at is null) then raise exception 'That person is archived, so nothing can be added to them'; end if;
  if k = 'property' and public.property_is_removed(i) then raise exception 'That home is in Removed, so nothing can be added to it'; end if;
  if k = 'lead' and not exists (select 1 from public.leads l where l.id = i and public.claude_lead_open(l)) then raise exception 'That lead is closed, or its home is a property file now. Add it to the person or the home instead'; end if;
  return t;
end $$;

-- a lead brings its person and its home, so what is filed shows on all three pages
create function public.claude_tags(p_refs jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o jsonb := '[]'::jsonb; r text; t jsonb; l public.leads;
begin
  if p_refs is null or jsonb_typeof(p_refs) <> 'array' or jsonb_array_length(p_refs) = 0 then raise exception 'Say who or which home it is about'; end if;
  if jsonb_array_length(p_refs) > 8 then raise exception 'That is too many people and places at once'; end if;
  for r in select jsonb_array_elements_text(p_refs) loop
    t := public.claude_ref(r);
    if not o @> jsonb_build_array(t) then o := o || t; end if;
    if t->>'kind' = 'lead' then
      select * into l from public.leads where id = (t->>'id')::uuid;
      if l.contact_id is not null then t := jsonb_build_object('kind', 'person', 'id', l.contact_id); if not o @> jsonb_build_array(t) then o := o || t; end if; end if;
      if l.property_id is not null then t := jsonb_build_object('kind', 'property', 'id', l.property_id); if not o @> jsonb_build_array(t) then o := o || t; end if; end if;
    end if;
  end loop;
  return o;
end $$;

create function public.claude_tag(p_tags jsonb, p_kind text) returns uuid language sql stable set search_path to 'public' as $$ select (x->>'id')::uuid from jsonb_array_elements(p_tags) with ordinality v(x, n) where x->>'kind' = p_kind and x->>'id' is not null order by n limit 1 $$;

-- a name to give Claude: never an email or a phone number kept where a name should be. (Tim himself sees it as it is.)
create function public.claude_a_name(n text) returns text language sql immutable set search_path to 'public' as $$ select case when n like '%@%' or length(regexp_replace(n, '\D', '', 'g')) >= 6 then null else n end $$;
create function public.claude_name(p_contact uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select case when public.is_agent() then n else coalesce(public.claude_a_name(n), 'Name not known') end from (select public.person_shown(p_contact) n) z $$;

-- the names to show for a filing's tags, as they are now
create function public.claude_names(p_tags jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select coalesce(jsonb_agg(x || jsonb_build_object('name', case x->>'kind' when 'person' then public.claude_name((x->>'id')::uuid)
      when 'property' then coalesce((select nullif(btrim(p.address), '') from public.properties p where p.id = (x->>'id')::uuid), 'a home with no address yet')
      else coalesce((select nullif(btrim(l.place), '') from public.leads l where l.id = (x->>'id')::uuid), 'a lead') end) order by n), '[]'::jsonb)
    from jsonb_array_elements(public.diary_tags_clean(p_tags)) with ordinality v(x, n) where x->>'id' is not null);
end $$;

-- every id that is now this record: itself, and any joined into it (097), so what was filed on those shows here
create function public.claude_same(p_kind text, p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare ids uuid[] := array[p_id]; nx uuid[];
begin
  for i in 1 .. 8 loop
    nx := case p_kind when 'person' then array(select c.id from public.crm_contacts c where c.archived_at is not null and c.custom->>'joined_to' = any (ids::text[]) and not c.id = any (ids))
      when 'property' then array(select p.id from public.properties p where p.replaced_by = any (ids) and not p.id = any (ids))
      else array(select l.id from public.leads l where l.joined->>'to' = any (ids::text[]) and not l.id = any (ids)) end;
    exit when cardinality(nx) = 0;
    ids := ids || nx;
  end loop;
  return (select jsonb_agg(jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', y))) from unnest(ids) y);
end $$;

create function public.claude_shown(f public.claude_filings) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', f.id, 'at', f.at, 'kind', f.kind, 'state', f.state, 'words', f.words, 'about', public.claude_names(f.tags), 'detail', f.detail, 'made', f.made, 'settled_at', f.settled_at, 'settled_by', f.settled_by) $$;

-- the same thing said again within ten minutes: the one already there
create function public.claude_again(p_print text) returns public.claude_filings language sql stable security definer set search_path to 'public' as $$
  select * from public.claude_filings where print = p_print and at > now() - interval '10 minutes' and state in ('in', 'waiting') order by at desc limit 1 $$;

create function public.claude_file(p_kind text, p_state text, p_words text, p_tags jsonb, p_detail jsonb, p_made jsonb, p_print text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare f public.claude_filings;
begin
  insert into public.claude_filings (kind, state, words, tags, detail, made, print) values (p_kind, p_state, p_words, p_tags, coalesce(p_detail, '{}'::jsonb), coalesce(p_made, '{}'::jsonb), p_print) returning * into f;
  return public.claude_shown(f);
end $$;

-- may they be contacted? The portal's own answer; for somebody archived, the marks that stay with them
create function public.claude_no_contact(p_contact uuid) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare c public.crm_contacts;
begin
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null then return false; end if;
  if c.archived_at is null then return not (public.person_reach_do(c.id)->>'ok')::boolean; end if;
  return c.status in ('do_not_contact', 'deceased') or coalesce((public.lockedon_on(c.id)).state, '') in ('matched', 'check') or exists (select 1 from public.outreach_stops s where s.contact_id = c.id and s.lifted_at is null);
end $$;

-- LockedOn's do-not-contact look at a number or email just added: what 107's lockedon_added does when Tim adds it (it leaves anyone else's adds alone).
-- Nothing to do when Tim is the one adding: the trigger has looked already
create function public.claude_mark_look(p_contact uuid, p_method uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare g public.lockedon_records; m public.crm_contact_methods;
begin
  if public.is_agent() then return; end if;
  select * into m from public.crm_contact_methods where id = p_method and contact_id = p_contact;
  if m.id is null or m.opted_out_at is not null then return; end if;
  g := public.lockedon_on(p_contact);
  if g.state in ('matched', 'check') then
    update public.crm_contact_methods set opted_out_at = now() where id = m.id;
    update public.lockedon_records q set fields = q.fields || jsonb_build_object('closed', (select coalesce(jsonb_agg(z), '[]'::jsonb) from jsonb_array_elements(coalesce(q.fields->'closed', '[]'::jsonb)) z where z->>'id' <> m.id::text) || jsonb_build_object('id', m.id, 'at', now())) where q.id = g.id;
  elsif m.kind in ('email', 'mobile', 'phone') then perform public.lockedon_look_now(p_contact, m.id); end if;
end $$;

-- a new way to reach someone, beside the ones there: the portal's own steps for an add (072's agent_contact_method), and its line in the history
create function public.claude_method_add(p_contact uuid, p_how text, p_value text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v text := btrim(regexp_replace(coalesce(p_value, ''), '[[:cntrl:]]', ' ', 'g')); k text := p_how; mid uuid; m public.crm_contact_methods; ch uuid; nv text;
begin
  if k not in ('phone', 'email') then raise exception 'Only a phone number or an email can be added'; end if;
  if v = '' then raise exception 'There is no number or email to add'; end if;
  v := public.claude_way(k, v);
  perform public.contact_take(p_contact, false, '{}'::uuid[], '{}'::uuid[], case when k = 'email' then 'lw0-person:' || v end);
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'That person is archived, so nothing can be added to them'; end if;
  nv := public.crm_norm_value(k, v);
  if exists (select 1 from public.crm_contact_methods x where x.contact_id = p_contact and x.value_norm = nv and ((k = 'email') = (x.kind = 'email'))) then raise exception 'That is already on their record'; end if;
  if k = 'email' then   -- the portal's own refusal says whose it is, so it isn't passed on
    begin perform public.contact_email_other(p_contact, v); exception when raise_exception then raise exception 'That email is already on someone else''s record. Tim can sort that out on the portal'; end;
  end if;
  mid := public.lead_method(p_contact, k, v, null, case k when 'email' then 'found' else 'given' end, case k when 'email' then 'Told to Claude' end, null);
  perform public.claude_mark_look(p_contact, mid);
  select * into m from public.crm_contact_methods where id = mid;
  ch := public.contact_change_put(p_contact, 'method_add', mid, 'Added ' || lower(public.contact_kind_word(m.kind, m.label)) || ' ' || public.contact_lbl(m.value) || ' (told to Claude)', '{}'::jsonb, to_jsonb(m));
  return jsonb_build_object('method', mid, 'change', ch, 'person', p_contact, 'value', m.value);
end $$;

-- a next step, only where none is waiting (a lead has one at a time)
create function public.claude_step_add(p_lead uuid, p_title text, p_due date) returns uuid language plpgsql security definer set search_path to 'public' as $$
declare l public.leads; i uuid;
begin
  select * into l from public.leads where id = p_lead for update;
  if l.id is null or l.status <> 'open' then raise exception 'That lead is closed'; end if;
  if exists (select 1 from public.crm_tasks where lead_id = l.id and done_at is null) then return null; end if;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values (p_title, (p_due + time '09:00') at time zone 'Pacific/Auckland', l.contact_id, l.property_id, 'lead', l.id) returning id into i;
  return i;
end $$;

create function public.claude_step_now(p_lead uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('title', t.title, 'due_on', to_char(t.due_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD')) from public.crm_tasks t where t.lead_id = p_lead and t.done_at is null order by t.due_at limit 1 $$;

-- a print of a lead as it stands, with every row that points at it; and of the person made for it, with every row that points at them. The tables are
-- found, not listed, so something added to the portal later counts too. Undo compares it: any difference is somebody's newer work, and the lead stays.
-- What was itself undone is no difference (a change to the person; another lead of Claude's); nor is an empty column a later migration adds
create function public.claude_seen(p_lead uuid, p_person uuid) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare o text; r record; j text; who uuid; off_ text[] := '{}'; offp text[]; ends text[];
begin
  -- (another lead that was undone is skipped only while it is just as Undo left it: a word written on it since is his, and counts)
  if p_person is not null then off_ := array(select f.made->>'lead' from public.claude_filings f where f.kind = 'lead' and f.state = 'undone' and f.made->>'lead' <> p_lead::text and f.seen_lead = public.claude_seen((f.made->>'lead')::uuid, null)); end if;
  offp := array(select x.id::text from public.lead_people x where x.lead_id::text = any (off_));
  ends := array(select concat(f.made->>'person', '|', f.made->>'home') from public.claude_filings f where f.kind = 'lead' and f.state = 'undone' and f.made->>'lead' = any (off_) and (f.made->>'owner_ended')::boolean);
  o := coalesce((select jsonb_strip_nulls(to_jsonb(l) - 'updated_at')::text from public.leads l where l.id = p_lead), '') || coalesce((select jsonb_strip_nulls(to_jsonb(c) - 'updated_at')::text from public.crm_contacts c where c.id = p_person), '')
    || coalesce((select jsonb_strip_nulls(to_jsonb(x) - 'updated_at')::text from public.leads l join public.crm_property_links x on x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = 'owner' and x.source = 'lead' where l.id = p_lead), '');
  for r in select c.conrelid::regclass::text as t, a.attname as col, c.confrelid = 'public.leads'::regclass as is_lead from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.contype = 'f' and c.confrelid in ('public.leads'::regclass, 'public.crm_contacts'::regclass) order by 1, 2 loop
    who := case when r.is_lead then p_lead else p_person end; continue when who is null;
    execute format('select string_agg(j::text, '','' order by j::text) from (select jsonb_strip_nulls(to_jsonb(x) - ''updated_at'') j from %s x where x.%I = $1%s) z where not coalesce(j->>''lead_id'' = any ($2), false)', r.t, r.col,
      case r.t when 'crm_contact_changes' then ' and x.undo_of is null and not exists (select 1 from public.crm_contact_changes u where u.undo_of = x.id)' when 'leads' then ' and not x.id::text = any ($2)'
        when 'person_links' then ' and not ((x.source = ''lead'' and x.source_id::text = any ($2)) or (x.source = ''lead_person'' and x.source_id::text = any ($3)))'
        when 'crm_property_links' then ' and not (not x.is_current and x.role = ''owner'' and x.source = ''lead'' and concat(x.contact_id, ''|'', x.property_id) = any ($4))' else '' end) into j using who, off_, offp, ends;
    if j is not null then o := o || '|' || r.t || '.' || r.col || '=' || j; end if;
  end loop;
  return public.claude_print(o);
end $$;

-- take back what a filing did. Used by Claude for its own filings and by Tim from the portal; refuses where something newer sits on top
create function public.claude_undo_do(p_id uuid, p_by text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare f public.claude_filings; t public.crm_tasks; ch public.crm_contact_changes; l public.leads; s0 jsonb; who uuid; r jsonb; md jsonb;
begin
  select * into f from public.claude_filings where id = p_id for update;
  if f.id is null then raise exception 'That is not something Claude filed'; end if;
  if f.state = 'undone' then return public.claude_shown(f); end if;
  if f.state not in ('in', 'waiting') then raise exception 'That one is settled, so it can''t be undone here'; end if;
  md := f.made;
  if f.state = 'in' and f.kind = 'step' then
    select * into t from public.crm_tasks where id = (md->>'task')::uuid for update;
    if t.id is null then null;   -- gone already
    elsif t.done_at is not null then raise exception 'That step is ticked off already, so it stays';
    elsif t.title is distinct from f.detail->>'title' or (t.due_at at time zone 'Pacific/Auckland')::date::text is distinct from f.detail->>'due_on' then raise exception 'That step was changed since, so it stays. Change it on the lead';
    else delete from public.crm_tasks where id = t.id; end if;
  elsif f.state = 'in' and f.kind = 'contact' then
    select * into ch from public.crm_contact_changes where id = (md->>'change')::uuid;
    if ch.id is null then raise exception 'That was changed since, so it stays. Change it on their page'; end if;
    perform public.contact_take(ch.contact_id, true);
    if not exists (select 1 from public.crm_contacts where id = ch.contact_id and archived_at is null) or not public.contact_change_open(ch.id) then raise exception 'That was changed since, so it stays. Change it on their page'; end if;
    s0 := public.contact_change_state(ch.contact_id, ch.what, ch.target);
    begin r := public.contact_method_remove(ch.contact_id, ch.target, false);
    exception when raise_exception then   -- the portal's own refusal can name an agreement and its home: Tim is told that, Claude isn't
      if p_by <> 'claude' then raise; end if;
      raise exception 'That is in use on the portal now, so it stays. Tim can change it on their page';
    end;
    perform public.contact_change_put(ch.contact_id, ch.what, ch.target, 'Undid: ' || ch.label, coalesce(s0, '{}'::jsonb), '{}'::jsonb, '[]'::jsonb, ch.id);
  elsif f.state = 'in' and f.kind = 'lead' then
    select * into l from public.leads where id = (md->>'lead')::uuid for update;
    who := case when coalesce((md->>'person_made')::boolean, false) then (md->>'person')::uuid end;
    if l.id is not null then
      if l.status <> 'open' then raise exception 'That lead is closed already, so there is nothing to undo'; end if;
      if l.became_file_at is not null then raise exception 'That home is a property file now, so the lead stays'; end if;
      if who is not null then
        perform public.contact_take(who, false);
        begin perform 1 from public.crm_contacts where id = who for update nowait; exception when lock_not_available then raise exception 'Busy, try again'; end;   -- so nothing being saved about them right now is missed
      end if;
      if exists (select 1 from public.claude_filings x where x.id <> f.id and x.state in ('in', 'waiting', 'done') and (x.tags @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l.id)) or (who is not null and x.tags @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', who))))) then
        raise exception 'More was filed on that lead after it was started. Undo that first, or close the lead on its page'; end if;
      if f.seen is distinct from public.claude_seen(l.id, who) then raise exception 'Something was added or changed on that lead, or about them, since. So it stays. You can close it on its page'; end if;
      update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other', closed_note = 'Undone: Claude had started it' where id = l.id;
      -- they are the owner of that home only because of this lead: that ends with it
      if coalesce((md->>'owner_made')::boolean, false) then
        update public.crm_property_links set is_current = false, ended_on = coalesce((md->>'owner_was')::date, (now() at time zone 'Pacific/Auckland')::date) where contact_id = (md->>'person')::uuid and property_id = l.property_id and role = 'owner' and source = 'lead' and is_current;
        if found then md := md || jsonb_build_object('owner_ended', true); end if;
      end if;
      -- a person made for this lead, with nothing else about them, is archived with it (Put back brings them back)
      if who is not null then
        update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'Claude' where id = who and archived_at is null;
        if found then md := md || jsonb_build_object('person_archived', true); end if;
      end if;
      update public.claude_filings set seen_off = public.claude_seen(l.id, who), seen_lead = public.claude_seen(l.id, null) where id = f.id;
    end if;
  end if;
  update public.claude_filings set made = md || jsonb_build_object('undone_from', f.state), state = 'undone', settled_at = now(), settled_by = p_by where id = f.id returning * into f;
  return public.claude_shown(f);
end $$;

-- ------------------------------------------------------------------ the connection (the service role's only)
-- a new pair of passes for a connection. Old ones it no longer needs are cleared
create function public.claude_pass_pair(p_connection uuid, p_access text, p_renew text) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  delete from public.claude_passes where connection_id = p_connection and ((kind = 'access' and ends_at < now()) or (kind = 'renew' and used_at < now() - interval '60 days'));
  insert into public.claude_passes (connection_id, kind, print, ends_at) values (p_connection, 'access', p_access, now() + interval '1 hour'), (p_connection, 'renew', p_renew, null);
end $$;

-- the code, for the first pair. Answers {ok} or {error}: never raised, so a code used twice still turns the connection off
create function public.claude_pass_swap(p_code text, p_challenge text, p_redirect text, p_access text, p_renew text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare p public.claude_passes; c public.claude_connections;
begin
  perform pg_advisory_xact_lock(hashtext('claude-connection'));
  select * into p from public.claude_passes where print = p_code and kind = 'code' for update;
  if p.id is null then return jsonb_build_object('error', 'invalid_grant'); end if;
  select * into c from public.claude_connections where id = p.connection_id for update;
  if p.used_at is not null then
    update public.claude_connections set off_at = now(), off_why = 'reused' where id = c.id and off_at is null;
    return jsonb_build_object('error', 'invalid_grant');
  end if;
  update public.claude_passes set used_at = now() where id = p.id;
  if c.off_at is not null or p.ends_at < now() or p.challenge is distinct from p_challenge or p.redirect is distinct from p_redirect then return jsonb_build_object('error', 'invalid_grant'); end if;
  update public.claude_connections set off_at = now(), off_why = 'replaced' where id <> c.id and off_at is null and on_at is not null;
  update public.claude_connections set on_at = now() where id = c.id;
  perform public.claude_pass_pair(c.id, p_access, p_renew);
  return jsonb_build_object('ok', true);
end $$;

create function public.claude_pass_renew(p_old text, p_access text, p_renew text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare p public.claude_passes; c public.claude_connections;
begin
  perform pg_advisory_xact_lock(hashtext('claude-connection'));
  select * into p from public.claude_passes where print = p_old and kind = 'renew' for update;
  if p.id is null then return jsonb_build_object('error', 'invalid_grant'); end if;
  select * into c from public.claude_connections where id = p.connection_id for update;
  if c.on_at is null or c.off_at is not null then return jsonb_build_object('error', 'invalid_grant'); end if;
  if p.used_at < now() - interval '2 minutes' then
    update public.claude_connections set off_at = now(), off_why = 'reused' where id = c.id;
    return jsonb_build_object('error', 'invalid_grant');
  end if;
  update public.claude_passes set used_at = coalesce(used_at, now()) where id = p.id;
  perform public.claude_pass_pair(c.id, p_access, p_renew);
  return jsonb_build_object('ok', true);
end $$;

-- Claude's own "disconnect"
create function public.claude_pass_end(p_pass text) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  update public.claude_connections set off_at = now(), off_why = 'claude' where off_at is null and id in (select connection_id from public.claude_passes where print = p_pass and kind in ('access', 'renew'));
end $$;

-- ------------------------------------------------------------------ what Claude can ask for
-- leads it may read: open, and not a property file yet
create function public.claude_lead_open(l public.leads) returns boolean language sql stable set search_path to 'public' as $$ select l.status = 'open' and l.became_file_at is null and l.joined is null $$;

-- was this person made by Claude? A second person of the same name made that way tells nobody where the first one lives
create function public.claude_made_them(p_contact uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.claude_filings f where f.kind = 'lead' and f.made->>'person' = p_contact::text and (f.made->>'person_made')::boolean) $$;

-- a lead Claude started doesn't open what else the portal holds. Unless Tim has an open lead of his own for them (or joined one into this), the only number
-- or email read back is one Claude was given itself, about them or on that lead. Notes on its home from before the lead are never read
create function public.claude_started(l public.leads) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.claude_filings f where f.kind = 'lead' and f.made->>'lead' = l.id::text) $$;
create function public.claude_held(l public.leads) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.claude_started(l) and not exists (select 1 from public.leads x where x.contact_id = l.contact_id and public.claude_lead_open(x) and not public.claude_started(x))
    and not exists (select 1 from public.leads x where x.id in (select (y->0->>'id')::uuid from jsonb_array_elements(public.claude_same('lead', l.id)) y) and not public.claude_started(x)) $$;

-- was Claude given this number or email itself, for that person or on that lead? (Words kept as a phone, with no digits, are never a match)
create function public.claude_given(l public.leads, m public.crm_contact_methods) returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.claude_filings f where (f.kind = 'contact' or (f.kind = 'lead' and (f.made->>'person_made')::boolean) or (f.kind = 'ask' and f.state = 'done' and f.detail->>'what' = 'change_contact'))
    and (f.tags @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l.id)) or coalesce(f.made->>'person', f.detail->>'person') in (select x->0->>'id' from jsonb_array_elements(public.claude_same('person', l.contact_id)) x))
    and case when m.kind = 'email' then nullif(lower(coalesce(f.made->>'value', f.detail->>'new_value', f.detail->>'email')), '') = m.value_norm else nullif(public.crm_norm_value('phone', coalesce(f.made->>'value', f.detail->>'new_value', f.detail->>'phone')), '') = m.value_norm end) $$;

-- the home (or homes) they own now. Told only to tell two people of one name apart
create function public.claude_home_of(p_contact uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select string_agg(distinct nullif(btrim(h.address), ''), ' and ') from public.crm_property_links x join public.properties h on h.id = x.property_id where x.contact_id = p_contact and x.is_current and x.role = 'owner' $$;

-- by name (theirs, or the one they go by), street (a lead's or a home's), or a whole phone number. An email, or part of a number, finds nothing: this is not a way to try them out
-- (Tim's limit, 28 Dec 2026: a lead's basics.) Someone who isn't an open lead is found by name or whole number only, and only their name is given, so a street
-- never says who lives there. Their own home is told only when two in the answer share a name, so he can say which
create function public.claude_find(p jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare q text := lower(btrim(regexp_replace(public.claude_plain(p->>'words'), '[[:cntrl:][:space:],]+', ' ', 'g'))); w text[]; dg text := ''; o jsonb;
begin
  if length(q) < 2 or length(q) > 100 then raise exception 'Give a name, a street or a phone number to look for'; end if;
  w := array(select x from unnest(string_to_array(q, ' ')) x where x <> '' limit 8);
  if q ~ '^[0-9 +().-]+$' then dg := public.claude_digits(q); end if;
  with hit as (
    select 'lead:' || l.id as ref, 'lead' as what, 1 as o, public.claude_name(l.contact_id) as name, coalesce(nullif(btrim(l.place), ''), h.address, '') as place, l.kind as lead_kind, l.contact_id as cid, l.property_id as pid
      from public.leads l left join public.properties h on h.id = l.property_id where public.claude_lead_open(l)
    union all
    select 'person:' || c.id, 'person', 2, public.claude_name(c.id), '', null, c.id, null
      from public.crm_contacts c where c.archived_at is null
    union all
    select 'home:' || h.id, 'home', 3, '', h.address, null, null, h.id from public.properties h where btrim(h.address) <> '' and not public.property_is_removed(h.id)
  ), m as (
    select hit.* from hit where case when dg <> '' then hit.cid is not null and exists (select 1 from public.crm_contact_methods y where y.contact_id = hit.cid and y.kind in ('mobile', 'phone') and right(regexp_replace(y.value, '\D', '', 'g'), length(dg)) = dg)
      else not exists (select 1 from unnest(w) x where strpos(lower(public.claude_plain(hit.name || ' ' || hit.place || ' ' || coalesce((select concat_ws(' ', public.claude_a_name(c.legal_name), public.claude_a_name(c.preferred_name)) from public.crm_contacts c where c.id = hit.cid), ''))), x) = 0) end
  ), top as (select m.*, row_number() over (order by m.o, m.name, m.place, m.ref) as i from m where not (m.what = 'person' and exists (select 1 from m m2 where m2.what = 'lead' and m2.cid = m.cid)) order by i limit 9)
  -- two in this very answer who share a name, the other not one Claude made
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('ref', z.ref, 'what', z.what, 'name', nullif(z.name, ''), 'place', case when z.what <> 'person' then nullif(z.place, '')
      when z.name <> 'Name not known' and exists (select 1 from top t where t.i <= 8 and t.cid <> z.cid and lower(public.claude_plain(t.name)) = lower(public.claude_plain(z.name)) and not public.claude_made_them(t.cid)) then public.claude_home_of(z.cid) end, 'lead_kind', z.lead_kind)) order by z.i) into o from top z;
  return jsonb_build_object('found', coalesce((select jsonb_agg(x order by n) from jsonb_array_elements(o) with ordinality v(x, n) where n <= 8), '[]'::jsonb), 'more', coalesce(jsonb_array_length(o), 0) > 8);
end $$;

create function public.claude_basics(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare l public.leads; ad text; k text; nt record; held boolean;
begin
  select * into l from public.leads where id = p_lead;
  if l.id is null or not public.claude_lead_open(l) then raise exception 'Only an open lead can be read back. Open their page on the portal instead'; end if;
  held := public.claude_held(l);
  select nullif(btrim(address), '') into ad from public.properties where id = l.property_id;
  k := public.sales_prop_key(ad);
  select v.words, v.at into nt from (
      select n.body as words, n.created_at as at from public.property_notes n where k is not null and n.prop_key = k and n.removed_at is null and (n.lead_id = l.id or (n.lead_id is null and (n.created_at >= l.created_at or not public.claude_started(l))))
      union all select f.words, f.at from public.claude_filings f where f.kind = 'note' and f.state = 'in' and f.tags @> any (array(select jsonb_array_elements(public.claude_same('lead', l.id))))
      union all select l.notes, l.created_at where btrim(l.notes) <> '') v order by v.at desc limit 1;
  return jsonb_strip_nulls(jsonb_build_object('ref', 'lead:' || l.id, 'lead_kind', l.kind, 'name', public.claude_name(l.contact_id), 'address', coalesce(ad, nullif(btrim(l.place), '')),
    'phones', (select jsonb_agg(m.value order by m.is_primary desc, m.created_at) from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind in ('mobile', 'phone') and m.opted_out_at is null and (not held or public.claude_given(l, m))),
    'emails', (select jsonb_agg(m.value order by m.is_primary desc, m.created_at) from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind = 'email' and m.opted_out_at is null and (not held or public.claude_given(l, m))),
    'on_the_portal', (select 'They have a phone or email on the portal that is not read back here. Tim can open their page' where exists (select 1 from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind in ('mobile', 'phone', 'email') and held and not public.claude_given(l, m))),
    'left_out', (select count(*) || case count(*) when 1 then ' number or email' else ' numbers or emails' end || ' they asked not to be contacted on' from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind in ('mobile', 'phone', 'email') and m.opted_out_at is not null and (not held or public.claude_given(l, m)) having count(*) > 0),
    'do_not_contact', case when public.claude_no_contact(l.contact_id) then true end,
    'last_note', left(nt.words, 600), 'last_note_on', to_char(nt.at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'),
    'next_step', public.claude_step_now(l.id)));
end $$;

create function public.claude_due(p jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare n int := case when coalesce(p->>'days', '') ~ '^\d{1,2}$' then (p->>'days')::int else 0 end; up date := (now() at time zone 'Pacific/Auckland')::date + n; o jsonb;
begin
  select jsonb_agg(x order by d, x->>'ref') into o from (
    select t.due_at d, jsonb_strip_nulls(jsonb_build_object('ref', 'lead:' || l.id, 'name', public.claude_name(l.contact_id), 'place', nullif(btrim(l.place), ''), 'step', t.title, 'due_on', to_char(t.due_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'),
        'phone', (select m.value from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind in ('mobile', 'phone') and m.opted_out_at is null and (not public.claude_held(l) or public.claude_given(l, m)) order by m.is_primary desc, m.created_at limit 1),
        'on_the_portal', case when public.claude_held(l) and exists (select 1 from public.crm_contact_methods m where m.contact_id = l.contact_id and m.kind in ('mobile', 'phone') and not public.claude_given(l, m)) then 'They have a phone on the portal that is not read back here. Tim can open their page' end,
        'do_not_contact', case when public.claude_no_contact(l.contact_id) then true end)) x
      from public.crm_tasks t join public.leads l on l.id = t.lead_id where t.done_at is null and public.claude_lead_open(l) and (t.due_at at time zone 'Pacific/Auckland')::date <= up order by t.due_at, l.id limit 21) z;
  return jsonb_build_object('due', coalesce((select jsonb_agg(x order by i) from jsonb_array_elements(o) with ordinality v(x, i) where i <= 20), '[]'::jsonb), 'more', coalesce(jsonb_array_length(o), 0) > 20, 'up_to', to_char(up, 'YYYY-MM-DD'));
end $$;

create function public.claude_day(p text, p_past boolean) returns date language plpgsql stable set search_path to 'public' as $$
declare d date; nz date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if coalesce(p, '') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Give the day as a date, like 2027-01-14'; end if;
  begin d := p::date; exception when others then raise exception 'That is not a real date'; end;
  if p_past and (d > nz or d < nz - 366) then raise exception 'That day should be today or earlier, within the last year'; end if;
  if not p_past and (d < nz or d > nz + 1830) then raise exception 'That day should be today or later'; end if;
  return d;
end $$;

-- could this name be them? The same name; the same surname with one first name inside the other (Pat, Patrick); or only a first name, on either side
create function public.claude_alike(c public.crm_contacts, p_name text) returns text language sql stable set search_path to 'public' as $$
  select case when public.norm_name(p_name) = '' then null when bool_or(public.norm_name(n) = public.norm_name(o)) then 'name'
    when bool_or(public.person_short_same(n, o) or ((position(' ' in public.norm_name(n)) = 0 or position(' ' in public.norm_name(o)) = 0) and public.person_nick_fits(public.person_first(n), public.person_first(o)))) then 'a name like it' end
    from (select public.claude_plain(x) n, public.claude_plain(p_name) o from unnest(array[c.display_name, c.legal_name, c.preferred_name]) x where coalesce(btrim(x), '') <> '') z $$;

create function public.claude_asked(p_key text) returns void language sql security definer set search_path to 'public' as $$
  update public.claude_connections set asked = (array[p_key] || array_remove(asked, p_key))[1:20] where on_at is not null and off_at is null $$;

create function public.claude_new_lead(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare k text := coalesce(p->>'kind', ''); nm text := public.lead_text(p, 'name', 200); ad text := public.lead_addr(public.lead_text(p, 'address', 300)); ph text := public.lead_text(p, 'phone', 40); em text := lower(public.lead_text(p, 'email', 200));
  met text := public.lead_text(p, 'how_met', 200); nt text := public.diary_words(p->>'notes', 4000); cid uuid; o jsonb; pr text; a public.claude_filings; r jsonb; hm uuid; dg text; q jsonb; newp boolean := coalesce((p->>'new_person') = 'true', false); newh boolean := coalesce((p->>'different_home') = 'true', false); lid uuid; tg jsonb; w text; own boolean; who uuid; mw uuid; was date; key text; seen_ text[] := (select asked from public.claude_connections where on_at is not null and off_at is null);
begin
  if k not in ('seller', 'buyer') then raise exception 'Say whether they might sell or want to buy'; end if;
  if nm = '' and ad = '' then raise exception 'A lead needs a name or an address'; end if;
  if em <> '' then em := public.claude_way('email', em); end if;
  if ph <> '' then ph := public.claude_way('phone', ph); end if;
  pr := public.claude_print('lead|' || k || '|' || lower(nm) || '|' || lower(ad) || '|' || regexp_replace(ph, '\D', '', 'g') || '|' || em || '|' || coalesce(p->>'person', ''));
  a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
  if nullif(p->>'person', '') is not null then
    o := public.claude_ref(p->>'person'); if o->>'kind' <> 'person' then raise exception 'Use the ref of a person'; end if; cid := (o->>'id')::uuid;
  elsif nm <> '' or ph <> '' or em <> '' then
    -- anyone it could be is asked about, never guessed
    dg := public.claude_digits(ph);
    with z as (select c.id, c.archived_at is not null as away, case when em <> '' and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = em) then 'email'
                              when dg <> '' and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and right(regexp_replace(m.value, '\D', '', 'g'), length(dg)) = dg) then 'phone'
                              else public.claude_alike(c, nm) end as same
              from public.crm_contacts c where c.archived_at is null or c.archived_by <> 'Claude'),   -- not one joined into another (no archived_by), nor one Claude's own Undo put away
         top as (select z.*, public.claude_name(z.id) as name, array_position(array['email', 'phone', 'name', 'a name like it'], z.same) o from z where z.same is not null order by o, z.away, z.id limit 8)
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('ref', case when not y.away then 'person:' || y.id end, 'name', y.name, 'same', y.same, 'archived', case when y.away then true end, 'do_not_contact', case when public.claude_no_contact(y.id) then true end,
             'place', case when y.name <> 'Name not known' and exists (select 1 from top t where t.id <> y.id and lower(public.claude_plain(t.name)) = lower(public.claude_plain(y.name)) and not public.claude_made_them(t.id)) then public.claude_home_of(y.id) end)) order by y.o, y.id) into o   -- two of one name: their home tells him which
      from top y;
    key := public.claude_print('who|' || lower(public.claude_plain(nm)) || '|' || dg || '|' || coalesce((select string_agg(coalesce(x->>'ref', x->>'name'), ',' order by coalesce(x->>'ref', x->>'name')) from jsonb_array_elements(o) x), ''));   -- the name, and who it was asked about
    if newp and exists (select 1 from jsonb_array_elements(o) x where x->>'same' = 'email' and x ? 'ref') then raise exception 'That email is already on someone''s record, so a new person can''t have it. Leave the email off, or use that person'; end if;
    -- "somebody else" counts only once it was asked: said straight away, nobody has looked at who it could be
    if o is not null and not (newp and key = any (seen_)) then perform public.claude_asked(key); return jsonb_build_object('ask', 'Someone on the portal could be this person. Ask Tim whether it is them. If it is, call new_lead again with their ref as person. If they are archived, Tim brings them back on the portal first. If they are marked do not contact, tell him so. If it is somebody else, call it again with new_person true.', 'could_be', o); end if;
  end if;
  if k = 'seller' and ad <> '' then
    select h.id into hm from public.properties h where lower(public.lead_addr(h.address)) = lower(ad) and not public.property_is_removed(h.id) order by h.created_at limit 1;
    if hm is null then
      select h.id, h.address into hm, w from public.properties h where btrim(h.address) <> '' and public.appraisal_addr_same(public.claude_plain(h.address), public.claude_plain(ad)) and not public.property_is_removed(h.id) order by h.created_at limit 1;
      key := public.claude_print('home|' || lower(ad));
      if hm is not null and newh and key = any (seen_) then hm := null; end if;
      if hm is not null then perform public.claude_asked(key); return jsonb_build_object('ask', 'A home on the portal looks like this address. Ask Tim whether it is the same one. If it is, call new_lead again with that exact address. If not, call it again with different_home true.', 'could_be', jsonb_build_array(jsonb_build_object('ref', 'home:' || hm, 'place', w))); end if;
    end if;
    if hm is not null then perform 1 from public.properties where id = hm for no key update; end if;   -- one at a time for a home (Put back holds it too)
    if hm is not null and not (select profile_only from public.properties where id = hm) then raise exception 'That address is already a property file, so it can''t be a new lead. Add a note to the home instead (home:%)', hm; end if;
    if hm is not null and exists (select 1 from public.leads l where l.property_id = hm and l.kind = 'seller' and public.claude_lead_open(l)) then
      raise exception 'There is already an open lead for that home. Use it instead (lead:%)', (select l.id from public.leads l where l.property_id = hm and l.kind = 'seller' and public.claude_lead_open(l) order by l.created_at desc limit 1); end if;
  end if;
  own := cid is not null and exists (select 1 from public.crm_property_links x where x.contact_id = cid and x.property_id = hm and x.role = 'owner' and x.is_current);   -- theirs already
  was := (select x.ended_on from public.crm_property_links x where x.contact_id = cid and x.property_id = hm and x.role = 'owner' and x.source = 'lead' and not x.is_current);   -- theirs once: Undo puts that day back
  r := public.lead_create_do(jsonb_strip_nulls(jsonb_build_object('kind', k, 'address', case when k = 'seller' then ad end, 'place', case when k = 'buyer' then ad end, 'different', case when newh then true end, 'came_from', met, 'notes', nt, 'contact_id', cid,
         'name', case when cid is null then nm end, 'phone', case when cid is null then ph end, 'email', case when cid is null then em end, 'phone_got', 'given', 'email_got', 'found', 'email_where', 'Told to Claude')));
  lid := (r->>'id')::uuid; who := (r->'person'->>'contact_id')::uuid;
  -- the portal takes the same name at the same home as that person. Here nobody was chosen, so nothing is filed (all of it goes back)
  if cid is null and who is not null and r->'person'->>'matched_by' <> 'new' then raise exception 'Someone of that name is already on that home, so a second person can''t be started there from here. Use their ref (person:%), or Tim can add the other one on the portal', who; end if;
  if cid is null and who is not null then foreach mw in array array(select x.id from public.crm_contact_methods x where x.contact_id = who order by x.created_at, x.id) loop perform public.claude_mark_look(who, mw); end loop; end if;
  tg := public.claude_tags(jsonb_build_array('lead:' || lid));
  q := jsonb_build_object('lead', lid, 'person', who, 'person_made', coalesce(r->'person'->>'matched_by', '') = 'new', 'home', r->>'property_id',
    'owner_was', was, 'owner_made', not own and exists (select 1 from public.crm_property_links x where x.contact_id = who and x.property_id = (r->>'property_id')::uuid and x.role = 'owner' and x.source = 'lead' and x.is_current));
  w := concat_ws(', ', nullif(nm, ''), nullif(ad, ''), case k when 'seller' then 'might sell' else 'wants to buy' end);
  r := public.claude_file('lead', 'in', w, tg, jsonb_strip_nulls(jsonb_build_object('kind', k, 'phone', nullif(ph, ''), 'email', nullif(em, ''), 'how_met', nullif(met, ''), 'notes', nullif(nt, ''))), q, pr);
  update public.claude_filings set seen = public.claude_seen(lid, case when (q->>'person_made')::boolean then who end) where id = (r->>'id')::uuid;
  if who is not null and public.claude_no_contact(who) then r := r || jsonb_build_object('do_not_contact', true); end if;
  if cid is not null and (ph <> '' or em <> '') then r := r || jsonb_build_object('not_added', 'They were already on the portal, so the phone or email was not added. Use add_contact if it is new.'); end if;
  return r;
end $$;

-- something that needs Tim's yes. Nothing is touched here: it waits on his Home
create function public.claude_ask(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare w text := coalesce(p->>'what', ''); tg jsonb; cid uuid; ld uuid; m public.crm_contact_methods; v text := btrim(coalesce(p->>'value', '')); nv text := btrim(regexp_replace(coalesce(p->>'new_value', ''), '[[:cntrl:]]', ' ', 'g')); d jsonb; ws text := public.diary_words(p->>'words', 4000); pr text; a public.claude_filings; n int;
begin
  tg := public.claude_tags(jsonb_build_array(p->>'who')); cid := public.claude_tag(tg, 'person'); ld := public.claude_tag(tg, 'lead');
  if w in ('remove_contact', 'change_contact') then
    if cid is null then raise exception 'Say which person it is'; end if;
    select count(*) into n from public.crm_contact_methods x where x.contact_id = cid and x.kind in ('mobile', 'phone', 'email') and x.value_norm = public.crm_norm_value(case when v like '%@%' then 'email' else 'phone' end, v);
    if v = '' or n <> 1 then raise exception 'That number or email is not on their record. Check it with Tim'; end if;
    select * into m from public.crm_contact_methods x where x.contact_id = cid and x.kind in ('mobile', 'phone', 'email') and x.value_norm = public.crm_norm_value(case when v like '%@%' then 'email' else 'phone' end, v);
    -- the new one has to be one: the question he is asked is made of it
    if w = 'change_contact' and nv = '' then raise exception 'Give the new number or email'; end if;
    if w = 'change_contact' then nv := public.claude_way(case m.kind when 'email' then 'email' else 'phone' end, nv); end if;
    d := jsonb_build_object('what', w, 'method', m.id, 'person', cid, 'value', m.value) || case when w = 'change_contact' then jsonb_build_object('new_value', nv) else '{}'::jsonb end;
    ws := case w when 'remove_contact' then 'Remove ' || m.value || ' from ' || public.claude_name(cid) || '?' else 'Change ' || m.value || ' to ' || nv || ' for ' || public.claude_name(cid) || '?' end;
  elsif w = 'change_step' then
    if ld is null then raise exception 'A next step sits on a lead. Say which lead'; end if;
    v := public.lead_text(p, 'words', 200); if v = '' then raise exception 'Say what the next step is'; end if;
    d := jsonb_build_object('what', w, 'lead', ld, 'title', v, 'due_on', public.claude_day(p->>'due_on', false), 'was', public.claude_step_now(ld)); ws := v;
  elsif w = 'message' then
    if cid is null then raise exception 'Say who it is to'; end if;
    if coalesce(p->>'how', '') not in ('email', 'text') then raise exception 'Say whether it is an email or a text'; end if;
    if ws = '' then raise exception 'Write the message first'; end if;
    if public.claude_no_contact(cid) then raise exception 'They are marked do not contact, so no message can be prepared'; end if;
    if p->>'how' = 'email' and not (public.person_reach_do(cid)->>'email')::boolean then raise exception 'They have asked not to get emails, so none can be prepared'; end if;
    d := jsonb_build_object('what', w, 'person', cid, 'how', p->>'how');
  elsif w = 'other' then
    if ws = '' then raise exception 'Say what you want Tim to decide'; end if;
    d := jsonb_build_object('what', w);
  else raise exception 'That is not something that can be asked for here'; end if;
  pr := public.claude_print('ask|' || tg::text || d::text || ws);
  a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
  return public.claude_file('ask', 'waiting', ws, tg, d, null, pr);
end $$;

create function public.claude_add(p_what text, p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare tg jsonb; ws text; pr text; a public.claude_filings; cid uuid; ld uuid; d date; dt jsonb; md jsonb; i uuid; n int;
begin
  if p_what = 'add_note' then
    tg := public.claude_tags(p->'about'); ws := public.diary_words(p->>'words', 4000);
    if ws = '' then raise exception 'There is no note to add'; end if;
    pr := public.claude_print('note|' || tg::text || ws); a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
    return public.claude_file('note', 'in', ws, tg, null, null, pr);
  elsif p_what = 'add_contact' then
    tg := public.claude_tags(jsonb_build_array(p->>'who')); cid := public.claude_tag(tg, 'person');
    if cid is null then raise exception 'There is no person on that yet, so there is nowhere to add it'; end if;
    pr := public.claude_print('contact|' || cid || coalesce(p->>'how', '') || lower(btrim(coalesce(p->>'value', '')))); a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
    md := public.claude_method_add(cid, coalesce(p->>'how', ''), p->>'value');
    return public.claude_file('contact', 'in', case p->>'how' when 'email' then 'Email ' else 'Phone ' end || (md->>'value'), tg, jsonb_build_object('how', p->>'how', 'value', md->>'value'), md, pr) || case when public.claude_no_contact(cid) then '{"do_not_contact":true}'::jsonb else '{}'::jsonb end;
  elsif p_what = 'add_step' then
    tg := public.claude_tags(jsonb_build_array(p->>'who')); ws := public.lead_text(p, 'words', 200); d := public.claude_day(p->>'due_on', false);
    if ws = '' then raise exception 'Say what the next step is'; end if;
    ld := public.claude_tag(tg, 'lead');
    if ld is null then   -- a person or a home with one open lead means that lead
      select count(*), (array_agg(l.id))[1] into n, ld from public.leads l where public.claude_lead_open(l) and (l.contact_id = public.claude_tag(tg, 'person') or l.property_id = public.claude_tag(tg, 'property'));
      if n > 1 then raise exception 'They have more than one open lead. Ask Tim which one, and use its ref'; end if;
      if n = 0 then raise exception 'A next step sits on an open lead, and there is none here. Offer to write it as a Diary draft with a next step (log_entry), or to start a lead'; end if;
      tg := public.claude_tags(jsonb_build_array('lead:' || ld));
    end if;
    dt := jsonb_build_object('title', ws, 'due_on', d, 'lead', ld);
    pr := public.claude_print('step|' || dt::text); a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
    i := public.claude_step_add(ld, ws, d);
    if i is null then   -- one is waiting: changing it is Tim's
      return public.claude_file('ask', 'waiting', ws, tg, dt || jsonb_build_object('what', 'change_step', 'was', public.claude_step_now(ld)), null, pr) || jsonb_build_object('waiting_because', 'That lead already has a next step, so changing it waits for Tim''s yes on the portal.');
    end if;
    return public.claude_file('step', 'in', ws, tg, dt, jsonb_build_object('task', i), pr);
  elsif p_what = 'log_entry' then
    tg := public.claude_tags(p->'about'); ws := public.diary_words(p->>'words', 10000); d := public.claude_day(coalesce(nullif(p->>'on', ''), to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD')), true);
    if coalesce(p->>'how', '') not in ('call', 'meeting', 'sms', 'email', 'open_home', 'door_knock', 'letter', 'direct_message', 'note', 'other') then raise exception 'Say how it happened: a call, a meeting, a text and so on'; end if;
    if ws = '' then raise exception 'Write what was said first'; end if;
    dt := jsonb_build_object('how', p->>'how', 'on', d);
    if public.lead_text(p, 'next_step', 200) <> '' then dt := dt || jsonb_build_object('step', jsonb_build_object('title', public.lead_text(p, 'next_step', 200), 'due_on', public.claude_day(p->>'next_step_due', false))); end if;
    pr := public.claude_print('entry|' || tg::text || dt::text || ws); a := public.claude_again(pr); if a.id is not null then return public.claude_shown(a) || jsonb_build_object('already', true); end if;
    return public.claude_file('entry', 'waiting', ws, tg, dt, null, pr);
  end if;
  raise exception 'That is not something Claude can do here';
end $$;

-- THE ONE DOOR. Everything the connection asks for comes through here, with the print of its pass
create function public.claude_do(p_pass text, p_what text, p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.claude_connections; r jsonb; rd boolean := p_what in ('find', 'read_lead', 'due', 'photo_link'); f public.claude_filings; tg jsonb; hm uuid; e text; st text; older public.claude_filings;
begin
  p_what := coalesce(p_what, ''); rd := coalesce(rd, false);
  select x.* into c from public.claude_connections x join public.claude_passes y on y.connection_id = x.id where y.print = p_pass and y.kind = 'access' and y.ends_at > now() for update of x;
  if c.id is null or c.on_at is null or c.off_at is not null then return jsonb_build_object('error', 'sign_in'); end if;
  if p_what = 'here' then return jsonb_build_object('ok', true); end if;   -- only asking whether the pass still works
  if c.hour_at < now() - interval '1 hour' then c.hour_at := now(); c.reads := 0; c.writes := 0; end if;
  if (rd and c.reads >= 200) or (not rd and c.writes >= 100) then return jsonb_build_object('error', 'refused', 'words', 'That is a lot in one hour, so the portal is having a rest. Try again in a while.'); end if;
  update public.claude_connections set last_used_at = now(), hour_at = c.hour_at, reads = c.reads + rd::int, writes = c.writes + (not rd)::int where id = c.id;
  -- who writes from here on: Claude. Never Tim, never a code given: is_agent() answers no
  perform set_config('request.jwt.claims', '{"email":"Claude","role":"service_role"}', true);
  if p is null or jsonb_typeof(p) <> 'object' then return jsonb_build_object('error', 'refused', 'words', 'Nothing was asked for'); end if;
  p := regexp_replace(p::text, U&'[\200B\200E\200F\202A-\202E\2060-\2069\FEFF]', '', 'g')::jsonb;   -- characters nobody can see, some of which turn the words around: Tim reads what is kept
  begin
    if p_what = 'find' then r := public.claude_find(p);
    elsif p_what = 'read_lead' then tg := public.claude_ref(p->>'lead'); if tg->>'kind' <> 'lead' then raise exception 'Only an open lead can be read back. Use the ref of a lead'; end if; r := public.claude_basics((tg->>'id')::uuid);
    elsif p_what = 'due' then r := public.claude_due(p);
    elsif p_what = 'photo_link' then
      tg := public.claude_tags(jsonb_build_array(p->>'home')); hm := public.claude_tag(tg, 'property');
      if hm is null then raise exception 'There is no home on that yet, so there is nowhere for photos'; end if;
      r := jsonb_build_object('home', hm, 'place', (select nullif(btrim(address), '') from public.properties where id = hm));
    elsif p_what = 'new_lead' then r := public.claude_new_lead(p);
    elsif p_what = 'ask_tim' then r := public.claude_ask(p);
    elsif p_what = 'undo' then
      if nullif(p->>'id', '') is not null then select * into f from public.claude_filings where id = public.diary_uuid(p->>'id');
      else   -- no id: always the last thing filed, so the same "undo that" sent twice takes back one thing. An older one needs its id, which is given
        select * into f from public.claude_filings where at > now() - interval '24 hours' order by at desc, id limit 1;
        select * into older from public.claude_filings where at > now() - interval '24 hours' and state in ('in', 'waiting') and id is distinct from f.id order by at desc, id limit 1;
        if f.state in ('done', 'no') then raise exception 'Tim has already settled the last thing filed, so it can''t be undone.%', case when older.id is not null then format(' To undo the one before it (%s), use its filing id %s', left(older.words, 100), older.id) else '' end; end if;
      end if;
      if f.id is null then raise exception 'There is nothing of Claude''s from today to undo'; end if;
      rd := f.state = 'undone';
      r := public.claude_undo_do(f.id, 'claude') || case when rd then jsonb_strip_nulls(jsonb_build_object('already', true, 'before_it', case when older.id is not null then jsonb_build_object('id', older.id, 'words', left(older.words, 100)) end)) else '{}'::jsonb end;
    else r := public.claude_add(p_what, p); end if;
  exception
    when raise_exception then get stacked diagnostics e = message_text; return jsonb_build_object('error', 'refused', 'words', e);
    when lock_not_available or deadlock_detected then return jsonb_build_object('error', 'refused', 'words', 'The portal was busy for a moment. Nothing was saved. Try again.');
    when others then get stacked diagnostics e = message_text, st = returned_sqlstate; raise warning 'claude_do % %', p_what, st; return jsonb_build_object('error', 'refused', 'words', 'That didn''t work, and nothing was saved.');
  end;
  return jsonb_build_object('ok', r);
end $$;

-- ------------------------------------------------------------------ Tim's own (is_agent(), so his code)
create function public.agent_claude_approve(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare i uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(auth.jwt()->>'aal', '') <> 'aal2' then raise exception 'Sign in with your code first, then connect Claude'; end if;
  if not public.claude_redirect_ok(p->>'redirect') then raise exception 'That didn''t come from Claude, so it wasn''t connected'; end if;
  if coalesce(p->>'challenge', '') !~ '^[A-Za-z0-9_-]{43}$' or coalesce(p->>'print', '') !~ '^[0-9a-f]{64}$' then raise exception 'That link is not complete. Start again in Claude'; end if;
  delete from public.claude_passes where kind = 'code' and used_at is null and ends_at < now() - interval '1 day';
  insert into public.claude_connections (approved_by) values (left(auth.jwt()->>'email', 254)) returning id into i;
  insert into public.claude_passes (connection_id, kind, print, ends_at, redirect, challenge) values (i, 'code', p->>'print', now() + interval '5 minutes', p->>'redirect', p->>'challenge');
  return jsonb_build_object('ok', true);
end $$;

create function public.agent_claude_off() returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.claude_connections set off_at = now(), off_why = 'tim' where off_at is null;   -- one still being connected goes too
  return public.agent_claude_state();
end $$;

create function public.agent_claude_state() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c public.claude_connections; wk timestamptz := date_trunc('week', now() at time zone 'Pacific/Auckland') at time zone 'Pacific/Auckland';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into c from public.claude_connections where on_at is not null order by on_at desc limit 1;
  return jsonb_build_object('on', c.id is not null and c.off_at is null, 'since', c.on_at, 'last_used_at', c.last_used_at, 'off_at', c.off_at, 'off_why', c.off_why,
    'week', (select jsonb_build_object('note', count(*) filter (where kind = 'note'), 'contact', count(*) filter (where kind = 'contact'), 'step', count(*) filter (where kind = 'step'), 'lead', count(*) filter (where kind = 'lead'),
        'entry', count(*) filter (where kind = 'entry'), 'ask', count(*) filter (where kind = 'ask'), 'undone', count(*) filter (where state = 'undone')) from public.claude_filings where at >= wk));
end $$;

-- Home: what waits for him, and what went in today
create function public.agent_claude_home() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare dy timestamptz := date_trunc('day', now() at time zone 'Pacific/Auckland') at time zone 'Pacific/Auckland';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('waiting', (select coalesce(jsonb_agg(public.claude_shown(f) order by f.at), '[]'::jsonb) from public.claude_filings f where f.state = 'waiting'),
    'today', (select coalesce(jsonb_agg(public.claude_shown(f) order by f.at desc), '[]'::jsonb) from public.claude_filings f where f.at >= dy and f.state in ('in', 'undone')));
end $$;

-- a person's, home's or lead's page: Claude's notes on it, and which steps, numbers and leads are from Claude
create function public.agent_claude_about(p_kind text, p_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_kind not in ('person', 'property', 'lead') or p_id is null then raise exception 'Nothing to look for'; end if;
  return (select coalesce(jsonb_agg(public.claude_shown(f) order by f.at desc), '[]'::jsonb) from public.claude_filings f
    where f.state in ('in', 'done') and f.tags @> any (array(select jsonb_array_elements(public.claude_same(p_kind, p_id)))));
end $$;

create function public.agent_claude_undo(p_id uuid, p_back boolean default false) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare f public.claude_filings; md jsonb; st text; i uuid; lid uuid; who uuid; same boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not coalesce(p_back, false) then return public.claude_undo_do(p_id, 'tim'); end if;
  select * into f from public.claude_filings where id = p_id for update;
  if f.id is null then raise exception 'That is not something Claude filed'; end if;
  if f.state <> 'undone' then return public.claude_shown(f); end if;
  st := coalesce(f.made->>'undone_from', 'in'); md := f.made - 'undone_from';
  if st = 'in' and f.kind = 'step' then
    i := public.claude_step_add(public.claude_tag(public.diary_tags_clean(f.tags), 'lead'), f.detail->>'title', (f.detail->>'due_on')::date);
    if i is null then raise exception 'That lead has another next step now, so this one can''t go back'; end if;
    md := jsonb_build_object('task', i);
  elsif st = 'in' and f.kind = 'contact' then
    md := public.claude_method_add(public.claude_tag(public.diary_tags_clean(f.tags), 'person'), f.detail->>'how', f.detail->>'value');
  elsif st = 'in' and f.kind = 'lead' then
    lid := (md->>'lead')::uuid; who := case when coalesce((md->>'person_made')::boolean, false) then (md->>'person')::uuid end;
    i := (select property_id from public.leads where id = lid); perform 1 from public.properties where id = i for no key update;   -- one at a time for a home, before anything of it is touched
    same := f.seen_off is not distinct from public.claude_seen(lid, who);   -- nothing touched while it was undone: what comes back is still only Claude's
    if coalesce((md->>'person_archived')::boolean, false) and exists (select 1 from public.crm_contacts where id = (md->>'person')::uuid and archived_at is not null) then perform public.agent_person_restore((md->>'person')::uuid); end if;
    if coalesce((md->>'owner_ended')::boolean, false) then update public.crm_property_links set is_current = true, ended_on = null where contact_id = (md->>'person')::uuid and property_id = (md->>'home')::uuid and role = 'owner' and source = 'lead' and not is_current; end if;
    md := md - 'person_archived' - 'owner_ended';
    if (select status from public.leads where id = (md->>'lead')::uuid) = 'closed' then
      if exists (select 1 from public.leads a join public.properties h on h.id = a.property_id where a.id = lid and a.kind = 'seller' and not h.profile_only) then raise exception 'That home is a property file now, so this lead stays closed'; end if;
      if exists (select 1 from public.leads a join public.leads b on b.property_id = a.property_id and b.id <> a.id and b.kind = 'seller' where a.id = lid and a.kind = 'seller' and public.claude_lead_open(b)) then raise exception 'Another lead is open for that home now, so this one stays closed'; end if;
      perform public.agent_lead_reopen(lid); end if;
    if same then update public.claude_filings set seen = public.claude_seen(lid, who) where id = f.id; end if;
  end if;
  update public.claude_filings set state = st, made = md, settled_at = null, settled_by = null where id = f.id returning * into f;
  return public.claude_shown(f);
end $$;

-- his yes. The change is made by the portal's own function for it, which checks him again
create function public.agent_claude_yes(p_id uuid, p jsonb default '{}'::jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare f public.claude_filings; r jsonb; md jsonb := '{}'::jsonb; ws text; tg jsonb; i uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into f from public.claude_filings where id = p_id for update;
  if f.id is null then raise exception 'That is not something Claude filed'; end if;
  if f.state = 'done' then return public.claude_shown(f); end if;
  if f.state <> 'waiting' then raise exception 'That one isn''t waiting any more'; end if;
  ws := f.words;
  if f.kind = 'entry' then
    if coalesce(p, '{}'::jsonb) ? 'words' then ws := public.diary_words(p->>'words', 10000); if ws = '' then raise exception 'Write a few words first'; end if; end if;
    tg := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diary_tags_clean(f.tags)) x where x->>'id' is not null);
    r := public.agent_diary_add(jsonb_build_object('client_key', f.id, 'channel', f.detail->>'how', 'words', ws, 'on', f.detail->>'on', 'tags', tg, 'step', f.detail->'step', 'source', 'diary'));
    md := jsonb_build_object('entry', r->>'id');
  elsif f.detail->>'what' in ('remove_contact', 'change_contact') then
    -- only the number or email the question was about: one changed since is another one now
    i := public.person_kept((f.detail->>'person')::uuid); perform public.contact_take(i, true);
    if not exists (select 1 from public.crm_contact_methods m where m.id = (f.detail->>'method')::uuid and m.contact_id = i and m.value = f.detail->>'value') then raise exception 'That number or email was changed or removed since Claude asked, so nothing was done. Look at their page'; end if;
  end if;
  if f.detail->>'what' = 'remove_contact' then
    r := public.agent_contact_method(i, jsonb_build_object('remove', true, 'id', f.detail->>'method'));
  elsif f.detail->>'what' = 'change_contact' then
    r := public.agent_contact_method(i, jsonb_build_object('edit', jsonb_build_object('id', f.detail->>'method', 'value', f.detail->>'new_value', 'confirm', coalesce((p->>'confirm') = 'true', false))));
    if r ? 'needs_confirm' then return public.claude_shown(f) || jsonb_build_object('needs_confirm', r->'needs_confirm'); end if;
  elsif f.detail->>'what' = 'change_step' then
    i := public.claude_tag(public.diary_tags_clean(f.tags), 'lead'); perform 1 from public.leads where id = i and status = 'open' for update;
    if not found then raise exception 'That lead is closed now, so its next step was left as it is'; end if;
    if coalesce(public.claude_step_now(i), 'null'::jsonb) is distinct from coalesce(f.detail->'was', 'null'::jsonb) then raise exception 'The next step on that lead was changed since Claude asked, so nothing was done. Look at the lead'; end if;
    if (f.detail->>'due_on')::date < (now() at time zone 'Pacific/Auckland')::date then raise exception 'That day has gone now, so nothing was done. Set the next step on the lead'; end if;
    perform public.agent_lead_step(i, jsonb_build_object('title', f.detail->>'title', 'due_on', f.detail->>'due_on'));
  end if;   -- a message or something else: Tim does it himself, and ticks it here
  update public.claude_filings set state = 'done', words = ws, made = md, settled_at = now(), settled_by = 'tim' where id = f.id returning * into f;
  return public.claude_shown(f);
end $$;

create function public.agent_claude_no(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare f public.claude_filings;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.claude_filings set state = 'no', settled_at = now(), settled_by = 'tim' where id = p_id and state = 'waiting' returning * into f;
  if f.id is null then select * into f from public.claude_filings where id = p_id; if f.id is null or f.state <> 'no' then raise exception 'That one isn''t waiting any more'; end if; end if;
  return public.claude_shown(f);
end $$;

-- ------------------------------------------------------------------ who can call what
do $grants$
declare r record;
begin
  for r in select p.oid::regprocedure as sig, p.proname as n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'claude\_%' or p.proname like 'agent\_claude\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.sig);
    if r.n like 'agent\_claude\_%' then execute format('grant execute on function %s to authenticated', r.sig);
    elsif r.n in ('claude_do', 'claude_pass_swap', 'claude_pass_renew', 'claude_pass_end') then execute format('grant execute on function %s to service_role', r.sig); end if;
  end loop;
end $grants$;
revoke all on function public.lead_create_do(jsonb), public.lead_person_do(uuid, jsonb), public.person_reach_do(uuid) from public, anon, authenticated, service_role;
