-- Rollback test for migration 109 (the Diary, passes 1 and 2). Run with onboarding/tests/diary-rollback.js, which puts the whole migration
-- inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: a count of
-- checks passed, then a line in CAPITALS for each that failed (none is a pass). The agent is simulated with request.jwt.claims. Made-up
-- names only ("Rb Mary Sample", "12 Rb Diary Road"); nothing is emailed, texted or sent to an AI.
-- On live: send `set local statement_timeout = '20s';` first in the same call.
do $t$
declare q jsonb; n_ok int := 0; bad text := ''; r jsonb; r2 jsonb; x text; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; e6 uuid; a1 uuid; a2 uuid; n int; fnn text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  mary uuid; ned uuid; dup uuid; p1 uuid; p2 uuid; p3 uuid; p4 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); pk uuid := gen_random_uuid(); g1 uuid; g2 uuid;
  c0 text; k0 text; t0 int; w text := E'  Mary said:\r\n"I''d take 600"  \n\n  100% sure_she did\t.'; w2 text := E'  Mary said:\n"I''d take 600"  \n\n  100% sure_she did\t.'; nz date := (now() at time zone 'Pacific/Auckland')::date;
  mig text; j1 uuid; j2 uuid; j3 uuid; h3 uuid; h1 uuid; h2 uuid; du2 uuid; x1 uuid; x2 uuid; sig0 text; tw timestamptz; m1 uuid; du uuid; k3 uuid := gen_random_uuid(); f0 jsonb; f1 jsonb; other int;
begin
  select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0 from public.signatures;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')), count(*) into c0, t0 from public.crm_communications m;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) into k0 from public.crm_communication_links m;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';

  mig := $mig$
set local lock_timeout = '5s';   -- (R2) it adds triggers to people, properties, leads and offers: never queue the portal behind a long query
do $x$ begin
  if to_regprocedure('public.property_ties_follow()') is null then raise exception 'Pipeline views (107 and 108) go live before this one'; end if;
  if md5(pg_get_functiondef('public.agent_lead_touch(uuid,jsonb)'::regprocedure)) <> '694eb2142ef4154f1edf354fb45cc157'
     or md5(pg_get_functiondef('public.agent_lead_use_record(uuid,uuid,text)'::regprocedure)) <> '7215aca3bfc725c8901385c2e6be6b3a'
     or md5(pg_get_functiondef('public.lead_person_join(uuid,uuid,uuid)'::regprocedure)) <> '2e03713c463674a33048638efd546fd8'
     or md5(pg_get_functiondef('public.agent_area_report_sent(uuid,text,boolean)'::regprocedure)) <> '782db5cd7356f483ab555cf0f019162f'
     or md5(pg_get_functiondef('public.agent_goal_double_join(uuid,uuid,text)'::regprocedure)) <> 'e469373e5ec494aac7b6187232c74afe'
     or md5(pg_get_functiondef('public.double_plan(text,uuid,uuid)'::regprocedure)) <> 'a28bfcb1aae6f9bdfac6a5e283bfc9c1'
     or md5(pg_get_functiondef('public.lead_tile_json(uuid)'::regprocedure)) <> '708ac98b2da663801f6bc637709a9766'
     or md5(pg_get_functiondef('public.agent_pipeline(uuid)'::regprocedure)) <> '739b35072438d9a6dbab94dd48dc073f' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

alter table public.crm_communications add column pre_diary boolean not null default true;
alter table public.crm_communications alter column pre_diary set default false;
alter table public.crm_communications
  add column day_only boolean not null default false,          -- he gave the day and no time: never shown with one
  add column phone_at timestamptz,                             -- written with no signal: when the phone says he saved it (created_at is when it reached here)
  add column corrects uuid references public.crm_communications(id),
  add column step jsonb check (jsonb_typeof(step) = 'object'),  -- (R1) {title, due_on}: the next step as he wrote it. The reminder is a crm_tasks row, which can change or go
  add column sent_print text,                                  -- (R2) the fingerprint of what the phone sent, to tell a resend from a change
  add column clock_off int;                                    -- (R1) seconds the phone's clock was out when it sent this (minus: fast); null when it was right
alter table public.properties add column replaced_by uuid references public.properties(id) on delete set null;
create index properties_replaced_by on public.properties (replaced_by) where replaced_by is not null;
create index crm_comm_corrects on public.crm_communications (corrects) where corrects is not null;
comment on column public.crm_communications.summary is '109: his original words, exactly as he wrote or spoke them. Never changed.';
create function public.guard_diary_entry() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.met is not null and (old.met_said is null or new.met_said is not distinct from old.met_said)
     and (to_jsonb(new) - 'met_said' - 'met_tidied_at') = (to_jsonb(old) - 'met_said' - 'met_tidied_at') then return new; end if;
  raise exception 'Records in % cannot be changed or deleted', tg_table_name;
end $$;
create trigger crm_communications_immutable before update or delete on public.crm_communications for each row execute function public.guard_diary_entry();
create function public.diary_recorded() returns trigger language plpgsql set search_path = public as $$
begin new.created_at := now(); new.pre_diary := false; return new; end $$;
create trigger crm_communications_recorded before insert on public.crm_communications for each row execute function public.diary_recorded();
create trigger crm_communications_no_truncate before truncate on public.crm_communications for each statement execute function public.no_change();

alter table public.crm_communication_links
  add column offer_id uuid references public.property_offers(id) on delete set null,
  add column gone jsonb not null default '{}'::jsonb check (jsonb_typeof(gone) = 'object');   -- {"person": "their name"} once their record was removed
alter table public.crm_communication_links drop constraint crm_communication_links_check;
alter table public.crm_communication_links add constraint crm_communication_links_check
  check (contact_id is not null or property_id is not null or lead_id is not null or offer_id is not null or gone <> '{}'::jsonb);
alter table public.crm_communication_links drop constraint crm_communication_links_contact_id_fkey;
alter table public.crm_communication_links add constraint crm_communication_links_contact_id_fkey foreign key (contact_id) references public.crm_contacts(id) on delete set null;
alter table public.crm_communication_links drop constraint crm_communication_links_property_id_fkey;
alter table public.crm_communication_links add constraint crm_communication_links_property_id_fkey foreign key (property_id) references public.properties(id) on delete set null;
drop index public.crm_cl_unique;
create unique index crm_cl_unique on public.crm_communication_links (communication_id, coalesce(contact_id, '00000000-0000-0000-0000-000000000000'::uuid),
  coalesce(property_id, '00000000-0000-0000-0000-000000000000'::uuid), coalesce(lead_id, '00000000-0000-0000-0000-000000000000'::uuid),
  coalesce(offer_id, '00000000-0000-0000-0000-000000000000'::uuid), role) where gone = '{}'::jsonb;
create index crm_cl_offer_idx on public.crm_communication_links (offer_id) where offer_id is not null;
create index crm_cl_comm_idx on public.crm_communication_links (communication_id);

create function public.diary_tag_gone() returns trigger language plpgsql security definer set search_path = public as $$
declare o jsonb := to_jsonb(old);
begin
  if tg_argv[0] = 'person' then
    update public.crm_communication_links set contact_id = null, gone = gone || jsonb_build_object('person',
      left(coalesce(nullif(btrim(o->>'display_name'), ''), nullif(btrim(o->>'legal_name'), ''), nullif(btrim(o->>'preferred_name'), ''), 'Someone'), 300)) where contact_id = old.id;
  elsif tg_argv[0] = 'property' then
    update public.crm_communication_links set property_id = null, gone = gone || jsonb_build_object('property', left(coalesce(nullif(btrim(o->>'address'), ''), 'A property'), 300)) where property_id = old.id;
  elsif tg_argv[0] = 'lead' then
    update public.crm_communication_links set lead_id = null, gone = gone || jsonb_build_object('lead', left(coalesce(nullif(btrim(o->>'place'), ''), 'A lead'), 300)) where lead_id = old.id;
  else
    update public.crm_communication_links set offer_id = null, gone = gone || jsonb_build_object('offer', 'An offer') where offer_id = old.id;
  end if;
  return old;
end $$;
create trigger crm_contacts_diary_gone before delete on public.crm_contacts for each row execute function public.diary_tag_gone('person');
create trigger properties_diary_gone before delete on public.properties for each row execute function public.diary_tag_gone('property');
create trigger leads_diary_gone before delete on public.leads for each row execute function public.diary_tag_gone('lead');
create trigger property_offers_diary_gone before delete on public.property_offers for each row execute function public.diary_tag_gone('offer');

create function public.diary_home_replaced() returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.crm_communication_links x where x.property_id = new.id and x.gone = '{}'::jsonb and exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = new.replaced_by
     and y.contact_id is not distinct from x.contact_id and y.lead_id is not distinct from x.lead_id and y.offer_id is not distinct from x.offer_id and y.role = x.role and y.gone = '{}'::jsonb);
  update public.crm_communication_links set property_id = new.replaced_by where property_id = new.id;
  return null;
end $$;
create trigger properties_diary_replaced after update of replaced_by on public.properties for each row when (new.replaced_by is not null and new.replaced_by is distinct from old.replaced_by) execute function public.diary_home_replaced();

drop policy crm_communications_agent on public.crm_communications;
drop policy crm_communication_links_agent on public.crm_communication_links;
create policy crm_communications_agent_read on public.crm_communications for select to authenticated using (public.is_agent());
create policy crm_communication_links_agent_read on public.crm_communication_links for select to authenticated using (public.is_agent());
revoke all on public.crm_communications, public.crm_communication_links from anon, authenticated, service_role;   -- (R1) the service role too
grant select on public.crm_communications, public.crm_communication_links to authenticated, service_role;

create table public.diary_tag_changes (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  at timestamptz not null default clock_timestamp(),
  by text not null check (length(by) <= 254),
  before jsonb not null check (jsonb_typeof(before) = 'array'),   -- [{kind, id, label}]
  after jsonb not null check (jsonb_typeof(after) = 'array')
);
create table public.diary_answers (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  batch uuid not null,                                            -- the phone's key for one press of Save: sent twice is kept once
  n int not null check (n between 1 and 20),
  question text not null check (length(question) between 1 and 400),
  answer text not null default '' check (length(answer) <= 5000),   -- '' = he skipped it
  at timestamptz not null default now(),
  by text not null check (length(by) <= 254),
  unique (batch, n)
);
create table public.diary_accounts (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  version int not null check (version >= 1),
  made_by text not null check (made_by in ('ai', 'tim')),
  model text,
  body text not null check (length(btrim(body)) between 1 and 20000),
  gaps jsonb not null default '[]'::jsonb check (jsonb_typeof(gaps) = 'array'),     -- what isn't recorded, said plainly
  flags jsonb not null default '[]'::jsonb check (jsonb_typeof(flags) = 'array'),   -- anything in it to check against his words: [{kind: word, left, not or say; text; find}]
  basis text not null,                                            -- the fingerprint of the words, answers and corrections it was written from
  made_at timestamptz not null default now(),
  approved_at timestamptz,
  approved_by text,
  unique (communication_id, version),
  check ((approved_at is null) = (approved_by is null))
);
create table public.diary_personal (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  client_key uuid not null unique,
  body text not null check (length(btrim(body)) between 1 and 10000),
  at timestamptz not null default now(),
  by text not null check (length(by) <= 254)
);
create index diary_tag_changes_entry on public.diary_tag_changes (communication_id, at);
create index diary_answers_entry on public.diary_answers (communication_id, at, n);
create index diary_personal_entry on public.diary_personal (communication_id, at);

create function public.guard_diary_account() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then   -- (R1) nothing starts approved
    if new.approved_at is not null or new.approved_by is not null then raise exception 'A diary account can only be approved, once. A change is a new version'; end if;
    new.made_at := now(); return new;
  end if;
  if tg_op = 'UPDATE' and old.approved_at is null and new.approved_at is not null
     and (to_jsonb(new) - 'approved_at' - 'approved_by') = (to_jsonb(old) - 'approved_at' - 'approved_by') then return new; end if;
  raise exception 'A diary account can only be approved, once. A change is a new version';
end $$;
create trigger diary_accounts_guard before insert or update or delete on public.diary_accounts for each row execute function public.guard_diary_account();
create trigger diary_tag_changes_immutable before update or delete on public.diary_tag_changes for each row execute function public.no_change();
create trigger diary_answers_immutable before update or delete on public.diary_answers for each row execute function public.no_change();
create trigger diary_personal_immutable before update or delete on public.diary_personal for each row execute function public.no_change();
do $x$ declare t text; begin
  foreach t in array array['diary_tag_changes', 'diary_answers', 'diary_accounts', 'diary_personal'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated, service_role', t);
    execute format('create trigger %I before truncate on public.%I for each statement execute function public.no_change()', t || '_no_truncate', t);
  end loop;
end $x$;

create function public.diary_words(p_text text, n int) returns text language plpgsql immutable set search_path = public as $$
declare v text := regexp_replace(replace(replace(coalesce(p_text, ''), E'\r\n', E'\n'), E'\r', E'\n'), '[\x01-\x08\x0b\x0c\x0e-\x1f\x7f]', '', 'g');
begin
  if btrim(v, E' \n\t') = '' then return ''; end if;
  if length(v) > n then raise exception 'That is too long (% characters at most)', n; end if;
  return v;
end $$;
create function public.diary_print(p jsonb) returns text language sql immutable set search_path = public as $$
  select md5(((p - 'sent_at' - 'phone_at' - 'tags' - case when p->>'at_clock' = 'true' then 'at' else '' end) || jsonb_build_object('tags',
    case when jsonb_typeof(p->'tags') = 'array' then (select coalesce(jsonb_agg(jsonb_build_object('kind', x->'kind', 'id', x->'id') order by x->>'kind', x->>'id'), '[]'::jsonb) from jsonb_array_elements(p->'tags') x) end))::text)
$$;
create function public.diary_uuid(p text) returns uuid language plpgsql immutable set search_path = public as $$
begin return p::uuid; exception when others then return null; end $$;

create function public.diary_tags_json(p_entry uuid) returns jsonb language sql stable security definer set search_path = public as $$
  with k as (select * from public.crm_communication_links where communication_id = p_entry),
  t as (
    select 1 o, 'person' kind, c.id, coalesce(nullif(btrim(c.display_name), ''), nullif(btrim(c.legal_name), ''), nullif(btrim(c.preferred_name), ''), 'Someone') as label, c.archived_at is not null removed
      from public.crm_contacts c where c.id in (select public.person_kept(contact_id) from k where contact_id is not null)   -- (R1) a joined person is the one they were joined to
    union all
    select 2, 'property', p.id, coalesce(nullif(btrim(p.address), ''), 'A place with no address now'), public.property_is_removed(p.id) from public.properties p where p.id in (select property_id from k)
    union all
    select 3, 'lead', l.id, coalesce(nullif(btrim(l.place), ''), case l.kind when 'seller' then 'Seller lead' else 'Buyer lead' end), false from public.leads l where l.id in (select lead_id from k)
    union all
    select 4, 'offer', f.id, 'Offer, ' || to_char(f.received_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'), false from public.property_offers f where f.id in (select offer_id from k)
    union all
    select 5, 'person', null::uuid, k.gone->>'person', true from k where k.gone ? 'person'
    union all
    select distinct 5, g.key, null::uuid, g.value, true from k, jsonb_each_text(k.gone) g where g.key <> 'person')
  select coalesce(jsonb_agg(jsonb_build_object('kind', t.kind, 'id', t.id, 'label', t.label, 'removed', t.removed) order by t.o, t.label, t.id), '[]'::jsonb) from t
$$;

create function public.diary_basis(p_entry uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce((select summary from public.crm_communications where id = p_entry), '')
    || '|' || coalesce((select string_agg(a.id::text, ',' order by a.id) from public.diary_answers a where a.answer <> ''
         and (a.communication_id = p_entry or a.communication_id in (select c.id from public.crm_communications c where c.corrects = p_entry))), '')   -- (R1) an answer on a correction counts
    || '|' || coalesce((select string_agg(c.id::text, ',' order by c.id) from public.crm_communications c where c.corrects = p_entry), ''))
$$;

create function public.diary_json(p_entry uuid, p_full boolean) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m public.crm_communications; o jsonb; b text; a public.diary_accounts; ap public.diary_accounts;
begin
  select * into m from public.crm_communications where id = p_entry;
  if m.id is null then return null; end if;
  select * into a from public.diary_accounts where communication_id = m.id order by version desc limit 1;
  select * into ap from public.diary_accounts where communication_id = m.id and approved_at is not null order by version desc limit 1;
  o := jsonb_build_object('id', m.id, 'channel', m.channel, 'direction', m.direction, 'words', coalesce(m.summary, ''), 'happened_at', m.occurred_at, 'day_only', m.day_only,
    'recorded_at', m.created_at, 'phone_at', m.phone_at, 'pre_diary', m.pre_diary, 'corrects', m.corrects, 'source', coalesce(m.source, ''),
    'met', case when m.met is not null then jsonb_strip_nulls(jsonb_build_object('how', m.met->>'how', 'who', m.met->>'who', 'sit', m.met->'sit', 'place', coalesce(m.met->>'place', m.met->>'street'))) end,   -- the chips tapped at a meeting (101)
    'days_late', greatest(0, (m.created_at at time zone 'Pacific/Auckland')::date - (m.occurred_at at time zone 'Pacific/Auckland')::date),
    'tags', public.diary_tags_json(m.id),
    'corrections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'words', coalesce(c.summary, ''), 'recorded_at', c.created_at) order by c.created_at, c.id), '[]'::jsonb) from public.crm_communications c where c.corrects = m.id),
    'files', (select coalesce(jsonb_agg(jsonb_build_object('key', f.k, 'id', d.id, 'kind', d.kind, 'name', d.name, 'path', d.path, 'thumb_path', d.thumb_path, 'mime_type', d.mime_type, 'removed', d.archived_at is not null) order by f.o), '[]'::jsonb)
        from jsonb_array_elements_text(case when m.pre_diary or m.client_key is null then '[]'::jsonb else m.attachments end) with ordinality f(k, o) left join public.property_documents d on d.client_key = public.diary_uuid(f.k)),
    'step', case when m.step is not null then m.step || coalesce((select jsonb_build_object('id', t.id, 'done_at', case when t.title = m.step->>'title' and (t.due_at at time zone 'Pacific/Auckland')::date = (m.step->>'due_on')::date then t.done_at end,   -- (R2) another step done isn't this one done
        'changed', t.title <> m.step->>'title' or (t.due_at at time zone 'Pacific/Auckland')::date <> (m.step->>'due_on')::date) from public.crm_tasks t where t.communication_id = m.id order by t.created_at limit 1),
        jsonb_build_object('id', null, 'done_at', null, 'changed', true)) end,
    'clock_off', m.clock_off, 'to_approve', a.id is not null and a.approved_at is null, 'approved_at', ap.approved_at,
    'approved_stale', ap.id is not null and ap.basis <> public.diary_basis(m.id));   -- (R1) approved, and words were added since
  if not p_full then return o; end if;
  b := public.diary_basis(m.id);
  return o || jsonb_build_object('basis', b,
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('question', x.question, 'answer', x.answer, 'at', x.at) order by x.at, x.batch, x.n), '[]'::jsonb) from public.diary_answers x where x.communication_id = m.id),
    'versions', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'version', x.version, 'made_by', x.made_by, 'body', x.body, 'gaps', x.gaps, 'flags', x.flags, 'made_at', x.made_at,
        'approved_at', x.approved_at, 'stale', x.basis <> b) order by x.version desc), '[]'::jsonb) from public.diary_accounts x where x.communication_id = m.id),
    'personal', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'at', x.at) order by x.at, x.id), '[]'::jsonb) from public.diary_personal x where x.communication_id = m.id),
    'tag_changes', (select coalesce(jsonb_agg(jsonb_build_object('at', x.at, 'before', x.before, 'after', x.after) order by x.at), '[]'::jsonb) from public.diary_tag_changes x where x.communication_id = m.id));
end $$;

create function public.diary_home_kept(p_id uuid) returns uuid language plpgsql stable security definer set search_path = public as $$
declare i uuid := p_id; nx uuid;
begin
  for n in 1 .. 8 loop
    select replaced_by into nx from public.properties where id = i and (btrim(coalesce(address, '')) = '' or public.property_is_removed(id));
    exit when nx is null; i := nx;
  end loop;
  return i;
end $$;

create function public.diary_tags_clean(p_tags jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t jsonb; k text; i uuid; found_it boolean; lb text; out jsonb := '[]'::jsonb; one jsonb; nx uuid;
begin
  if p_tags is null or jsonb_typeof(p_tags) = 'null' then return out; end if;
  if jsonb_typeof(p_tags) <> 'array' or jsonb_array_length(p_tags) > 30 then raise exception 'Too many people and places on one entry'; end if;
  for t in select * from jsonb_array_elements(p_tags) loop
    k := t->>'kind'; i := public.diary_uuid(t->>'id');
    if k is null or k not in ('person', 'property', 'lead', 'offer') or i is null then raise exception 'Choose who or where from the list'; end if;
    if k = 'person' then
      found_it := exists (select 1 from public.crm_contacts where id = i);
      if found_it then i := coalesce(public.person_kept(i), i); end if;
    elsif k = 'property' then
      i := public.diary_home_kept(i);   -- (R2)
      found_it := exists (select 1 from public.properties where id = i);
    elsif k = 'lead' then
      for n in 1 .. 8 loop select public.diary_uuid(joined->>'to') into nx from public.leads where id = i; exit when nx is null; i := nx; end loop;   -- the lead it was joined to (097)
      found_it := exists (select 1 from public.leads where id = i);
    else found_it := exists (select 1 from public.property_offers where id = i); end if;
    lb := left(btrim(regexp_replace(coalesce(t->>'label', ''), '[[:cntrl:]]', ' ', 'g')), 300);
    one := case when found_it then jsonb_build_object('kind', k, 'id', i)
      else jsonb_build_object('kind', k, 'id', null, 'label', coalesce(nullif(lb, ''), case k when 'person' then 'Someone' when 'property' then 'A property' when 'lead' then 'A lead' else 'An offer' end)) end;
    if not out @> jsonb_build_array(one) then out := out || one; end if;
  end loop;
  return out;
end $$;

create function public.diary_tags_put(p_entry uuid, p_tags jsonb) returns void language plpgsql security definer set search_path = public as $$
declare props uuid[]; used uuid[] := '{}'; t record; p uuid; g record;
begin
  props := array(select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = 'property' and x->>'id' is not null);
  for t in select x->>'kind' kind, (x->>'id')::uuid id from jsonb_array_elements(p_tags) x where x->>'id' is not null and x->>'kind' in ('lead', 'offer') loop
    if t.kind = 'lead' then select property_id into p from public.leads where id = t.id; else select property_id into p from public.property_offers where id = t.id; end if;
    if p is not null and p = any (props) then used := used || p; else p := null; end if;
    insert into public.crm_communication_links (communication_id, property_id, lead_id, offer_id, role, matched_by)
    values (p_entry, p, case when t.kind = 'lead' then t.id end, case when t.kind = 'offer' then t.id end, 'about', 'manual');
  end loop;
  insert into public.crm_communication_links (communication_id, property_id, role, matched_by) select p_entry, x, 'about', 'manual' from unnest(props) x where not (x = any (used));
  insert into public.crm_communication_links (communication_id, contact_id, role, matched_by, created_at)
  select p_entry, (x->>'id')::uuid, 'about', 'manual', clock_timestamp() from jsonb_array_elements(p_tags) x where x->>'kind' = 'person' and x->>'id' is not null;
  for g in select x->>'kind' kind, x->>'label' label from jsonb_array_elements(p_tags) x where x->>'id' is null loop
    insert into public.crm_communication_links (communication_id, role, matched_by, gone) values (p_entry, 'about', 'manual', jsonb_build_object(g.kind, g.label));
  end loop;
end $$;

create function public.diary_tag_one(p_tags jsonb, p_org jsonb, p_kind text) returns uuid language sql immutable security definer set search_path = public as $$
  select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = p_kind
    and ((select count(*) from jsonb_array_elements(p_tags) y where y->>'kind' = p_kind) = 1 or p_org @> jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', x->>'id'))) limit 1
$$;

create function public.diary_take(p_tags jsonb, p_lead uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  for i in 1 .. 8 loop
    begin
      perform 1 from public.crm_contacts where id in (select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = 'person') for no key update nowait;
      perform 1 from public.properties where id in (select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = 'property') for key share nowait;
      perform 1 from public.leads where id in (select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = 'lead') for key share nowait;
      perform 1 from public.property_offers where id in (select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = 'offer') for key share nowait;
      if p_lead is not null then perform 1 from public.leads where id = p_lead for no key update nowait; end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

create function public.agent_diary_add(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k uuid := public.diary_uuid(p->>'client_key'); ch text := coalesce(p->>'channel', ''); w text := public.diary_words(p->>'words', 20000); at timestamptz; d date; dayonly boolean := false;
  ph timestamptz; ex uuid; cor public.crm_communications; tags jsonb; tags2 jsonb; files jsonb := '[]'::jsonb; ti text; due date; ld uuid; cid uuid; dirn text; off int; kept public.crm_communications; src text; nz date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if k is null then raise exception 'The entry needs its own key'; end if;
  perform pg_advisory_xact_lock(hashtext('diary:' || k));
  select id into ex from public.crm_communications where client_key = k::text;
  if ex is not null then
    select * into kept from public.crm_communications where id = ex;
    return public.diary_json(ex, true) || jsonb_build_object('existing', true, 'differs', kept.sent_print is distinct from public.diary_print(p));
  end if;
  if ch not in ('call', 'meeting', 'sms', 'email', 'open_home', 'door_knock', 'letter', 'note', 'direct_message', 'sighting', 'other') then raise exception 'Choose how'; end if;
  if coalesce(p->>'corrects', '') <> '' then
    select * into cor from public.crm_communications where id = public.diary_uuid(p->>'corrects');
    if cor.id is null then raise exception 'The entry to correct is not there'; end if;
    if cor.corrects is not null then select * into cor from public.crm_communications where id = cor.corrects; end if;   -- always linked to the first
    perform pg_advisory_xact_lock(hashtext('diary-entry:' || cor.id));   -- (R1) its account can't be approved while this is on its way in
  end if;
  if w = '' and (ch in ('note', 'other') or cor.id is not null) then raise exception 'Write a few words first'; end if;
  if cor.id is not null then ch := 'note'; end if;   -- a correction is a note under the first entry, never a second call or visit
  if coalesce(p->>'sent_at', '') ~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then
    begin off := round(extract(epoch from now() - (p->>'sent_at')::timestamptz)); exception when others then off := null; end;
    if abs(off) <= 120 then off := null; end if;
  end if;
  if coalesce(p->>'phone_at', '') ~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then
    begin ph := (p->>'phone_at')::timestamptz + make_interval(secs => coalesce(off, 0)); exception when others then ph := null; end;
    if ph > now() then ph := now(); end if;
    if ph < timestamptz '2020-01-01' then ph := null; end if;
  end if;
  if coalesce(p->>'on', '') <> '' then
    if p->>'on' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;
    begin d := (p->>'on')::date; exception when others then raise exception 'Check the date'; end;
    if d > nz then raise exception 'That date is in the future'; end if;
    dayonly := true; at := least((d + time '12:00') at time zone 'Pacific/Auckland', now());
  elsif coalesce(p->>'at', '') <> '' then
    if p->>'at' !~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then raise exception 'Check the date'; end if;
    begin at := (p->>'at')::timestamptz; exception when others then raise exception 'Check the date'; end;
    if (p->>'at_clock') = 'true' then at := at + make_interval(secs => coalesce(off, 0)); end if;
    if at > now() + (case when p->>'at_clock' = 'true' then interval '1 hour' else interval '2 minutes' end) then raise exception 'That date is in the future'; end if;
    at := least(at, now());
  else at := coalesce(ph, now()); end if;
  if at < timestamptz '1990-01-01' then raise exception 'Check the date'; end if;
  if jsonb_typeof(p->'files') = 'array' then
    if jsonb_array_length(p->'files') > 20 then raise exception 'Up to 20 photos on one entry'; end if;
    if exists (select 1 from jsonb_array_elements_text(p->'files') f where public.diary_uuid(f) is null) then raise exception 'Each photo needs its own key'; end if;
    files := p->'files';
  end if;
  src := case when p->>'source' in ('diary', 'person', 'property', 'lead') then p->>'source' else 'diary' end;
  dirn := case when ch in ('note', 'sighting') then 'internal' when p->>'direction' in ('in', 'out', 'internal') then p->>'direction' else 'out' end;
  ti := public.lead_text(coalesce(nullif(p->'step', 'null'::jsonb), '{}'::jsonb), 'title', 200);
  if ti <> '' then
    if coalesce(p->'step'->>'due_on', '') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Choose the day'; end if;
    begin due := (p->'step'->>'due_on')::date; exception when others then raise exception 'Choose the day'; end;
  end if;
  if cor.id is not null and p->'tags' is null then
    tags := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diary_tags_json(cor.id)) x where x->>'id' is not null);
  else tags := p->'tags'; end if;
  for i in 1 .. 4 loop   -- read, take, read again: a person joined or a record removed in between is seen
    tags2 := public.diary_tags_clean(tags);
    ld := case when ti <> '' then (select (x->>'id')::uuid from jsonb_array_elements(tags2) x where x->>'kind' = 'lead' and x->>'id' is not null limit 1) end;
    perform public.diary_take(tags2, ld);
    exit when public.diary_tags_clean(tags) = tags2;
    if i = 4 then raise exception 'Busy, try again'; end if;
  end loop;
  insert into public.crm_communications (channel, direction, occurred_at, day_only, phone_at, summary, source, client_key, corrects, attachments, step, clock_off, sent_print)
  values (ch, dirn, at, dayonly, ph, nullif(w, ''), src, k::text, cor.id, files, case when ti <> '' then jsonb_build_object('title', ti, 'due_on', to_char(due, 'YYYY-MM-DD')) end, off, public.diary_print(p)) returning id into cid;
  perform public.diary_tags_put(cid, tags2);
  if cor.id is not null and p->'tags' is null then   -- (R1) and the names of anyone removed since
    insert into public.crm_communication_links (communication_id, role, matched_by, gone) select cid, 'about', 'manual', x.gone from public.crm_communication_links x where x.communication_id = cor.id and x.gone <> '{}'::jsonb;
  end if;
  if ch not in ('sighting', 'note') and cor.id is null then
    update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, at), at) where id in (select (x->>'id')::uuid from jsonb_array_elements(tags2) x where x->>'kind' = 'person');
  end if;
  if ti <> '' then
    if ld is not null and exists (select 1 from public.crm_tasks t where t.lead_id = ld and t.done_at is null) then ld := null; end if;
    insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id, communication_id)
    values (ti, (due + time '09:00') at time zone 'Pacific/Auckland', (select (x->>'id')::uuid from jsonb_array_elements(tags2) x where x->>'kind' = 'person' and x->>'id' is not null limit 1),
      (select (x->>'id')::uuid from jsonb_array_elements(tags2) x where x->>'kind' = 'property' and x->>'id' is not null limit 1), 'diary', ld, cid);
  end if;
  return public.diary_json(cid, true) || jsonb_build_object('existing', false, 'differs', false);
end $$;

create function public.agent_diary_get(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  o := public.diary_json(p_id, true);
  if o is null then raise exception 'Entry not found'; end if;
  return o;
end $$;

create function public.agent_diary_list(p jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare n int := 40; f text := coalesce(p->>'filter', ''); per uuid := public.diary_uuid(p->>'person'); pro uuid := public.diary_uuid(p->>'property'); led uuid := public.diary_uuid(p->>'lead');
  bat timestamptz; bid uuid := public.diary_uuid(p->'before'->>'id'); ws text[]; ids uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if (coalesce(p->>'person', '') <> '' and per is null) or (coalesce(p->>'property', '') <> '' and pro is null) or (coalesce(p->>'lead', '') <> '' and led is null) then   -- (R1) never everyone's by mistake
    raise exception 'Choose who or where from the list';
  end if;
  if coalesce(p->>'limit', '') ~ '^\d{1,3}$' then n := greatest(1, least(100, (p->>'limit')::int)); end if;
  begin bat := (p->'before'->>'at')::timestamptz; exception when others then bat := null; end;
  ws := array(select '%' || replace(replace(replace(x, '\', '\\'), '%', '\%'), '_', '\_') || '%' from regexp_split_to_table(btrim(left(coalesce(p->>'q', ''), 200)), '\s+') x where x <> '');
  ids := array(
    select m.id from public.crm_communications m
     where (bat is null or bid is null or (m.occurred_at, m.id) < (bat, bid))
       and (f <> 'calls' or m.channel = 'call') and (f <> 'in_person' or m.channel in ('meeting', 'open_home', 'door_knock', 'event'))
       and (f <> 'to_approve' or (select a.approved_at is null from public.diary_accounts a where a.communication_id = m.id order by a.version desc limit 1))
       and (per is null or exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = per))
       and (led is null or exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.lead_id = led))
       and (pro is null or exists (select 1 from public.crm_communication_links x left join public.leads l on l.id = x.lead_id left join public.property_offers o on o.id = x.offer_id
              where x.communication_id = m.id and pro in (x.property_id, l.property_id, o.property_id)))
       and (cardinality(ws) = 0 or not exists (select 1 from unnest(ws) w where not (coalesce(m.summary, '') ilike w or coalesce(m.subject, '') ilike w or concat_ws(' ', m.met->>'how', m.met->>'who', m.met->>'sit', m.met->>'place', m.met->>'street') ilike w
              or exists (select 1 from jsonb_array_elements(public.diary_tags_json(m.id)) t where t->>'label' ilike w)
              or exists (select 1 from public.diary_answers a where a.communication_id = m.id and a.answer ilike w))))
     order by m.occurred_at desc, m.id desc limit n + 1);
  return jsonb_build_object('entries', (select coalesce(jsonb_agg(public.diary_json(x.id, false) order by x.o), '[]'::jsonb) from unnest(ids) with ordinality x(id, o) where x.o <= n),
    'more', cardinality(ids) > n,
    'to_approve', (select count(*) from (select distinct on (a.communication_id) a.approved_at from public.diary_accounts a order by a.communication_id, a.version desc) z where z.approved_at is null));
end $$;

create function public.agent_diary_tags(p_id uuid, p_tags jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare was jsonb; tags jsonb; had jsonb; org jsonb; cur jsonb; pe uuid; ho uuid; le uuid; made timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if p_tags is null or jsonb_typeof(p_tags) <> 'array' then raise exception 'Nothing to save'; end if;   -- (R1) an empty list takes them all off; nothing at all doesn't
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || p_id));
  for i in 1 .. 8 loop
    tags := public.diary_tags_clean(p_tags);
    if exists (select 1 from jsonb_array_elements(tags) x where x->>'id' is null) then raise exception 'One of those has been removed. Choose again'; end if;
    begin
      perform public.diary_take(tags, null);
      perform 1 from public.crm_communication_links where communication_id = p_id order by id for update nowait;
      exit when public.diary_tags_clean(p_tags) = tags;
    exception when lock_not_available then null;   -- all let go, and tried again
    end;
    if i = 8 then raise exception 'Busy, try again'; end if;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  had := public.diary_tags_json(p_id);
  was := (select coalesce(jsonb_agg(jsonb_build_object('kind', x->'kind', 'id', x->'id')), '[]'::jsonb) from jsonb_array_elements(had) x where x->>'id' is not null);
  if was @> tags and tags @> was then return public.diary_json(p_id, true); end if;
  cur := public.diary_tags_clean((select jsonb_agg(jsonb_build_object('kind', k.key, 'id', k.value)) from jsonb_each_text((select jsonb_strip_nulls(jsonb_build_object('person', x.contact_id, 'property', x.property_id, 'lead', x.lead_id)) from public.crm_communication_links x
    where x.communication_id = p_id and x.contact_id is not null and (x.property_id is not null or x.lead_id is not null) order by x.created_at, x.id limit 1)) k));
  update public.crm_communication_links set contact_id = null, property_id = null, lead_id = null, offer_id = null where communication_id = p_id and gone <> '{}'::jsonb;
  delete from public.crm_communication_links where communication_id = p_id and gone = '{}'::jsonb;
  perform public.diary_tags_put(p_id, tags);
  select created_at into made from public.crm_communications where id = p_id and met is not null;
  if found then
    org := public.diary_tags_clean((select jsonb_agg(x) from jsonb_array_elements(coalesce((select c.before from public.diary_tag_changes c where c.communication_id = p_id order by c.at, c.id limit 1), had)) x where x->>'id' is not null));
    pe := coalesce(public.diary_tag_one(tags, org, 'person'), public.diary_tag_one(tags, cur, 'person'));
    if not cur @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', pe)) then cur := '[]'::jsonb; end if;
    le := coalesce(public.diary_tag_one(tags, org, 'lead'), public.diary_tag_one(tags, cur, 'lead'));
    ho := coalesce((select l.property_id from public.leads l where l.id = le and org @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', le)) and tags @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', l.property_id))), public.diary_tag_one(tags, org, 'property'), public.diary_tag_one(tags, cur, 'property'));
    if pe is not null then
      update public.crm_communication_links set lead_id = null where communication_id = p_id and gone = '{}'::jsonb and contact_id is null and offer_id is null and lead_id = le and property_id is not null and property_id is distinct from ho;   -- that lead's own home, tagged too, keeps its row
      delete from public.crm_communication_links where communication_id = p_id and gone = '{}'::jsonb and contact_id is null and offer_id is null and (property_id is null or property_id = ho) and (lead_id is null or lead_id = le);
      update public.crm_communication_links set property_id = ho, lead_id = le, created_at = made where communication_id = p_id and gone = '{}'::jsonb and contact_id = pe;   -- the first of its rows, as it was
    end if;
  end if;
  insert into public.diary_tag_changes (communication_id, by, before, after) values (p_id, coalesce(auth.jwt()->>'email', 'agent'),
    (select coalesce(jsonb_agg(x - 'removed'), '[]'::jsonb) from jsonb_array_elements(had) x), (select coalesce(jsonb_agg(x - 'removed'), '[]'::jsonb) from jsonb_array_elements(public.diary_tags_json(p_id)) x));   -- (R1) with the names
  return public.diary_json(p_id, true);
end $$;

create function public.agent_diary_answer(p_id uuid, p_batch uuid, p_items jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x jsonb; i int := 0; q text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if p_batch is null or jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 20 then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || (select coalesce(corrects, id) from public.crm_communications where id = p_id)));   -- (R2) an answer on a correction counts for the first entry's account
  if exists (select 1 from public.diary_answers where batch = p_batch) then
    if exists (select 1 from public.diary_answers where batch = p_batch and communication_id <> p_id) then raise exception 'Those answers are on another entry'; end if;
    return public.diary_json(p_id, true) || jsonb_build_object('differs', (select jsonb_agg(jsonb_build_array(a.question, a.answer) order by a.n) from public.diary_answers a where a.batch = p_batch)
      is distinct from (select jsonb_agg(jsonb_build_array(btrim(public.diary_words(z.x->>'question', 400)), public.diary_words(z.x->>'answer', 5000)) order by z.o) from jsonb_array_elements(p_items) with ordinality z(x, o)));
  end if;
  for x in select * from jsonb_array_elements(p_items) loop
    i := i + 1; q := btrim(public.diary_words(x->>'question', 400));
    if q = '' then raise exception 'Nothing to save'; end if;
    insert into public.diary_answers (communication_id, batch, n, question, answer, by) values (p_id, p_batch, i, q, public.diary_words(x->>'answer', 5000), coalesce(auth.jwt()->>'email', 'agent'));
  end loop;
  return public.diary_json(p_id, true);
end $$;

create function public.agent_diary_personal(p_id uuid, p_key uuid, p_body text) returns jsonb language plpgsql security definer set search_path = public as $$
declare w text := public.diary_words(p_body, 10000); ex uuid; old text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if p_key is null or w = '' then raise exception 'Write a few words first'; end if;
  perform pg_advisory_xact_lock(hashtext('diary:' || p_key));
  select communication_id, body into ex, old from public.diary_personal where client_key = p_key;
  if ex is distinct from p_id and ex is not null then raise exception 'That note is on another entry'; end if;
  if ex is null then insert into public.diary_personal (communication_id, client_key, body, by) values (p_id, p_key, w, coalesce(auth.jwt()->>'email', 'agent')); end if;
  return public.diary_json(p_id, true) || jsonb_build_object('differs', ex is not null and old <> w);   -- (R1)
end $$;

create function public.agent_diary_account_edit(p_id uuid, p_from uuid, p_body text, p_basis text) returns jsonb language plpgsql security definer set search_path = public as $$
declare w text := btrim(public.diary_words(p_body, 20000), E' \n\t'); a public.diary_accounts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if w = '' then raise exception 'Write a few words first'; end if;
  if coalesce(p_basis, '') !~ '^[0-9a-f]{32}$' then raise exception 'Open the entry again, then save'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || p_id));
  select * into a from public.diary_accounts where communication_id = p_id order by version desc limit 1;
  if a.id is distinct from p_from then raise exception 'There is a newer version. Open it and try again'; end if;
  if a.id is not null and a.body = w and a.basis = p_basis then return public.diary_json(p_id, true); end if;
  insert into public.diary_accounts (communication_id, version, made_by, body, gaps, flags, basis) values (p_id, coalesce(a.version, 0) + 1, 'tim', w, coalesce(a.gaps, '[]'::jsonb),
    (select coalesce(jsonb_agg(f order by o), '[]'::jsonb) from jsonb_array_elements(coalesce(a.flags, '[]'::jsonb)) with ordinality z(f, o)
      where not (coalesce(f->>'kind', '') = 'word' and position(lower(f->>'find') in lower(w)) = 0) and not (coalesce(f->>'kind', '') = 'left' and position(lower(f->>'find') in lower(regexp_replace(w, '\s+', ' ', 'g'))) > 0)), p_basis);
  return public.diary_json(p_id, true);
end $$;

create function public.agent_diary_account_approve(p_account uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.diary_accounts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.diary_accounts where id = p_account;
  if a.id is null then raise exception 'Account not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || a.communication_id));
  select * into a from public.diary_accounts where id = p_account;
  if a.approved_at is not null then return public.diary_json(a.communication_id, true); end if;
  if exists (select 1 from public.diary_accounts x where x.communication_id = a.communication_id and x.version > a.version) then raise exception 'There is a newer version. Open it and try again'; end if;
  if a.basis <> public.diary_basis(a.communication_id) then raise exception 'You have added to this entry since the account was written. Write it up again, or edit it, then approve it'; end if;
  update public.diary_accounts set approved_at = now(), approved_by = coalesce(auth.jwt()->>'email', 'agent') where id = a.id;
  return public.diary_json(a.communication_id, true);
end $$;

create function public.agent_diary_steps() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at, 'entry_id', t.communication_id, 'tags', public.diary_tags_json(t.communication_id)) order by t.due_at, t.id), '[]'::jsonb)
    from public.crm_tasks t where t.source = 'diary' and t.lead_id is null and t.communication_id is not null and t.done_at is null);
end $$;
create function public.agent_diary_step_done(p_task uuid) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.crm_tasks set done_at = now() where id = p_task and source = 'diary' and lead_id is null and done_at is null;
  return public.agent_diary_steps();
end $$;

create or replace function public.agent_lead_touch(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.leads; ch text := coalesce(p->>'channel', ''); who uuid; r jsonb; q jsonb; at timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id;
  if l.id is null then raise exception 'Lead not found'; end if;
  if nullif(p->>'contact_id', '') is not null then begin who := (p->>'contact_id')::uuid; exception when others then raise exception 'That person is not on this goal'; end; end if;
  if who is not null and who is distinct from l.contact_id and not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = who) then raise exception 'That person is not on this goal'; end if;
  who := coalesce(who, l.contact_id);
  if ch not in ('call', 'letter', 'door_knock', 'direct_message', 'sighting', 'meeting', 'email', 'sms', 'note', 'other') then raise exception 'Choose how'; end if;
  if who is null and l.property_id is null then raise exception 'Add the person first, then log the touch'; end if;
  q := jsonb_build_object('client_key', coalesce(public.diary_uuid(p->>'client_key'), gen_random_uuid()), 'channel', ch, 'direction', p->>'direction', 'words', public.diary_words(p->>'summary', 2000), 'source', 'lead',
    'tags', (select jsonb_agg(z) from (values (jsonb_build_object('kind', 'lead', 'id', l.id), true), (jsonb_build_object('kind', 'person', 'id', who), who is not null), (jsonb_build_object('kind', 'property', 'id', l.property_id), l.property_id is not null)) v(z, has) where has));
  if coalesce(p->>'at', '') ~ '^\d{4}-\d{2}-\d{2}$' then q := q || jsonb_build_object('on', p->>'at');
  elsif coalesce(p->>'at', '') <> '' then
    begin at := (p->>'at')::timestamptz; exception when others then raise exception 'Check the date'; end;
    q := q || jsonb_build_object('at', at);
  end if;
  r := public.agent_diary_add(q);
  return (select to_jsonb(x) from public.crm_communications x where x.id = (r->>'id')::uuid);
end $$;

CREATE OR REPLACE FUNCTION public.agent_lead_use_record(p_id uuid, p_property uuid, p_address text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.leads; old public.properties; tg public.properties; a text := public.lead_addr(p_address); k0 text; k1 text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into l from public.leads where id = p_id for update;
  if l.id is null then raise exception 'Lead not found'; end if;
  if l.property_id is null then raise exception 'A buyer lead has no property address'; end if;
  select * into old from public.properties where id = l.property_id for update;
  if not old.profile_only then raise exception 'This property is a file now. Change its address on the property file'; end if;
  select * into tg from public.properties where id = p_property for update;
  if tg.id is null or tg.id = old.id then raise exception 'That record is not there now'; end if;
  if not tg.profile_only then raise exception 'That address is a property file. Close this lead and capture it again from that address, so the place keeps one record'; end if;
  if public.property_is_removed(tg.id) then raise exception 'That address is a property file in Removed'; end if;
  if length(a) < 3 or not (lower(public.lead_addr(tg.address)) = lower(a) or public.appraisal_addr_same(tg.address, a)) then raise exception 'That record is for another address'; end if;
  if exists (select 1 from public.property_documents d where d.property_id = old.id) then raise exception 'This lead''s place has its own photos or documents, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.property_fact_values f where f.property_id = old.id) then raise exception 'This lead''s place has its own profile, so it keeps its own record. Close this lead and capture it again from that address'; end if;
  if exists (select 1 from public.leads o where o.property_id = old.id and o.id <> l.id) then raise exception 'Another lead shares this place, so it keeps its own record'; end if;
  update public.leads set property_id = tg.id, place = case when place = '' or place = old.address then left(tg.address, 300) else place end where id = l.id;
  update public.person_links set property_id = tg.id, updated_at = now() where property_id = old.id and ((source = 'lead' and source_id = l.id) or (source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id)));
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
  select o.contact_id, tg.id, 'owner', true, current_date, 'lead' from public.crm_property_links o
   where o.property_id = old.id and o.role = 'owner' and o.is_current and o.source = 'lead'
  on conflict (contact_id, property_id, role) do update set
    is_current = case when x.source = 'lead' then true else x.is_current end,
    ended_on = case when x.source = 'lead' then null else x.ended_on end;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and source = 'lead';
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, notes, source)   -- 099
  select o.contact_id, tg.id, o.role, true, o.started_on, o.notes, o.source from public.crm_property_links o where o.property_id = old.id and o.is_current and o.role in ('enquirer', 'open_home_attendee', 'viewing')   -- 099
  on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null, started_on = greatest(x.started_on, excluded.started_on);   -- 099
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and is_current and role in ('enquirer', 'open_home_attendee', 'viewing');   -- 099
  update public.crm_tasks set property_id = tg.id where lead_id = l.id and property_id = old.id;
  k0 := public.sales_prop_key(old.address); k1 := public.sales_prop_key(tg.address);
  if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
  if old.address <> '' and not exists (select 1 from public.crm_property_links x where x.property_id = old.id and x.is_current) then update public.properties set address = '' where id = old.id; end if;
  update public.properties set replaced_by = null where id in (old.id, tg.id) and replaced_by is not null;   -- 109: the old one too, so a pointer left from before is never taken for this one
  if exists (select 1 from public.properties x where x.id = old.id and x.address = '') and not exists (select 1 from public.crm_property_links x where x.property_id = old.id and x.is_current) then   -- 109: its address can be blank while somebody is there
    update public.crm_tasks set property_id = tg.id where property_id = old.id and source = 'diary';   -- 109
    update public.properties set replaced_by = tg.id where id = old.id;   -- 109
  else   -- 109
    update public.crm_tasks t set property_id = tg.id where t.property_id = old.id and t.source = 'diary' and exists (select 1 from public.crm_communication_links x where x.communication_id = t.communication_id and x.lead_id = l.id and x.property_id = old.id);   -- 109
    delete from public.crm_communication_links x where x.lead_id = l.id and x.property_id = old.id and x.gone = '{}'::jsonb and exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = tg.id   -- 109
       and y.contact_id is not distinct from x.contact_id and y.lead_id is not distinct from x.lead_id and y.offer_id is not distinct from x.offer_id and y.role = x.role and y.gone = '{}'::jsonb);   -- 109
    update public.crm_communication_links set property_id = tg.id where lead_id = l.id and property_id = old.id;   -- as it was
  end if;   -- 109
  return (select to_jsonb(x) from public.leads x where x.id = l.id);
end $function$;

create or replace function public.agent_area_report_sent(p_id uuid, p_how text, p_on boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; cid uuid; t uuid; at_ timestamptz; wasc timestamptz; tg jsonb; tg2 jsonb; hp uuid;   -- 109: tg, tg2, hp
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtextextended('area_report_person:' || coalesce(public.person_kept((select z.contact_id from public.area_reports z where z.id = p_id))::text, p_id::text), 0));
  r := public.area_report_hold(p_id);
  cid := public.person_kept(r.contact_id);
  if p_on then
    if r.status = 'draft' then raise exception 'Make the report first'; end if;
    if r.status = 'off' then raise exception 'The link is off. Turn it on first'; end if;
    if r.sent_at is not null then return public.area_report_state(r.id); end if;
    if p_how is null or p_how not in ('text', 'email', 'link') then raise exception 'Choose how it went'; end if;
    for i in 1 .. 4 loop   -- 109: a place let go since for the record already kept: the entry is about the one kept (one still in use is itself)
      hp := public.diary_home_kept(r.property_id); perform public.area_report_take(r.lead_id, cid, hp);   -- 109
      exit when public.diary_home_kept(r.property_id) is not distinct from hp;   -- 109
      if i = 4 then raise exception 'Busy, try again'; end if;   -- 109
    end loop;   -- 109
    at_ := clock_timestamp();   -- after the locks, so of two sends to one person the later always has the later time
    if cid is not null or r.property_id is not null then
      insert into public.crm_communications (channel, direction, occurred_at, summary, source)
      values (case p_how when 'text' then 'sms' when 'email' then 'email' else 'other' end, 'out', at_,
        'Sent an area report: ' || coalesce(public.area_report_units(r.suburbs)->0->>'name', 'Dunedin') || coalesce(', for ' || nullif(split_part(coalesce(r.subject->>'address', ''), ',', 1), ''), ''), 'area_report') returning id into t;
      insert into public.crm_communication_links (communication_id, contact_id, property_id, role, matched_by, lead_id) values (t, cid, hp, 'about', 'manual', r.lead_id);   -- 109: hp
    end if;
    if cid is not null then
      select c.last_contacted_at into wasc from public.crm_contacts c where c.id = cid;
      update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, at_), at_) where id = cid;
    end if;
    update public.area_reports set status = 'sent', sent_at = at_, sent_how = p_how, sent_touch = t, sent_prev = wasc where id = r.id;
  else
    if r.sent_at is null then return public.area_report_state(r.id); end if;
    if r.sent_touch is not null then perform pg_advisory_xact_lock(hashtext('diary-entry:' || r.sent_touch)); end if;   -- 109: before any of his records, as every correction does
    perform public.area_report_take(r.lead_id, cid, r.property_id, r.sent_at);
    if r.sent_touch is not null then   -- 109: and whoever its entry is about now, who may not be who the report was for (tags put right, a place swapped): never waited for
      for i in 1 .. 5 loop   -- 109
        select coalesce(jsonb_agg(jsonb_build_object('kind', k.kind, 'id', k.id) order by k.kind, k.id), '[]'::jsonb) into tg2 from public.crm_communication_links x,
          lateral (values ('person', x.contact_id), ('property', x.property_id), ('lead', x.lead_id), ('offer', x.offer_id)) k(kind, id) where x.communication_id = r.sent_touch and k.id is not null;   -- 109
        exit when tg2 = tg;   -- 109: read, take, read again: nothing moved in between
        tg := tg2; perform public.diary_take(tg, null);   -- 109
        if i = 5 then raise exception 'Busy, try again'; end if;   -- 109
      end loop;   -- 109
    end if;   -- 109
    update public.area_reports set status = case when status = 'sent' then 'ready' else status end, sent_at = null, sent_how = null, sent_touch = null, sent_prev = null where id = r.id;
    if r.sent_touch is not null then   -- 109: an entry is never taken away, so a correction goes under it, about the same people and places
      insert into public.crm_communications (channel, direction, occurred_at, summary, source, corrects)   -- 109
      select m.channel, m.direction, clock_timestamp(), 'Not sent after all.', 'area_report', m.id from public.crm_communications m where m.id = r.sent_touch returning id into t;   -- 109
      insert into public.crm_communication_links (communication_id, contact_id, property_id, lead_id, offer_id, role, matched_by, gone)   -- 109
      select t, x.contact_id, x.property_id, x.lead_id, x.offer_id, x.role, x.matched_by, x.gone from public.crm_communication_links x where x.communication_id = r.sent_touch and t is not null;   -- 109
    end if;   -- 109
    if cid is not null then
      update public.crm_contacts set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))
       where id = cid and last_contacted_at = r.sent_at;
      update public.area_reports y set sent_prev = case when y.sent_prev = r.sent_at then r.sent_prev else greatest(y.sent_prev, r.sent_prev) end
       where y.id <> r.id and y.sent_at is not null and (y.sent_prev = r.sent_at or y.sent_at > r.sent_prev) and public.person_kept(y.contact_id) = cid;
    end if;
  end if;
  if r.lead_id is not null and r.kind = 'seller' then perform public.area_report_mark(r.lead_id); end if;
  return public.area_report_state(r.id);
end $$;

CREATE OR REPLACE FUNCTION public.lead_person_join(p_lead uuid, p_dup uuid, p_target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.lead_people; t public.lead_people; l public.leads; gone boolean;   -- 097: w, said and dt went with the last part
begin
  if p_lead is null or p_dup is null or p_target is null or p_dup = p_target then return; end if;
  perform 1 from public.crm_contacts where id in (p_dup, p_target) order by id for update;   -- 063: a file being filed with either waits for the join, and the join for it
  select * into l from public.leads where id = p_lead;
  select * into d from public.lead_people where lead_id = p_lead and contact_id = p_dup for update;
  select * into t from public.lead_people where lead_id = p_lead and contact_id = p_target for update;
  if d.id is not null and t.id is not null then
    delete from public.person_links where source = 'lead_person' and source_id = t.id;
    delete from public.lead_people where id = t.id;
    update public.lead_people set contact_id = p_target, part = t.part, connect_first = d.connect_first or t.connect_first where id = d.id;
  elsif d.id is not null then
    update public.lead_people set contact_id = p_target where id = d.id;
  end if;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead_person' and source_id = d.id and contact_id = p_dup;
  update public.person_links set contact_id = p_target, updated_at = now() where source = 'lead' and source_id = p_lead and contact_id = p_dup;
  update public.leads set contact_id = p_target where id = p_lead and contact_id = p_dup;
  perform public.lead_stamp_connected(p_lead);   -- (R2) joined onto a contact: the goal is connected
  update public.leads set told_by_contact_id = p_target where id = p_lead and told_by_contact_id = p_dup;
  update public.crm_tasks set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  update public.crm_communication_links x set contact_id = p_target where x.contact_id = p_dup and (x.lead_id = p_lead or exists (select 1 from public.crm_communication_links z where z.communication_id = x.communication_id and z.lead_id = p_lead))   -- 109: a diary entry tags the person and the lead apart
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.contact_id = p_target
                      and coalesce(y.property_id, '00000000-0000-0000-0000-000000000000') = coalesce(x.property_id, '00000000-0000-0000-0000-000000000000') and y.role = x.role);
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  perform public.person_join_rest(p_lead, p_dup, p_target);   -- 097: the same lines, now a function of their own
end $function$;

CREATE OR REPLACE FUNCTION public.agent_goal_double_join(p_keep uuid, p_go uuid, p_seen text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare back jsonb; k public.leads; g public.leads; moved jsonb; o text[] := '{}'; t public.crm_tasks; w public.crm_profiles; nt text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'); me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('goal', p_keep, p_go);
  back := public.double_ready('goal', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.leads where id = p_keep; select * into g from public.leads where id = p_go;
  moved := public.double_moving('goal', p_go);
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if t.source = 'diary' and t.communication_id is not null then update public.crm_tasks set lead_id = null where id = t.id;   -- 109: a diary entry's step stays beside its entry, in Needs you, as one written while the goal had a step does
      elsif coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  update public.lead_people x set lead_id = p_keep, connect_first = false where x.lead_id = p_go and not exists (select 1 from public.lead_people y where y.lead_id = p_keep and y.contact_id = x.contact_id);
  delete from public.crm_communication_links x where x.lead_id = p_go and x.gone = '{}'::jsonb and exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.lead_id = p_keep   -- 109
     and y.contact_id is not distinct from x.contact_id and y.property_id is not distinct from x.property_id and y.offer_id is not distinct from x.offer_id and y.role = x.role and y.gone = '{}'::jsonb);   -- 109
  update public.crm_communication_links set lead_id = p_keep where lead_id = p_go;
  update public.property_notes set lead_id = p_keep where lead_id = p_go;
  update public.report_signups set lead_id = p_keep where lead_id = p_go;
  update public.area_reports set lead_id = p_keep where lead_id = p_go;
  update public.outreach_rows set lead_id = p_keep where lead_id = p_go;   -- 103
  perform public.lockedon_repoint('lead_id', p_go, p_keep);   -- 107: what LockedOn has said of it
  select * into w from public.crm_profiles x where x.lead_id = p_go;
  if found then
    if not exists (select 1 from public.crm_profiles x where x.lead_id = p_keep) then update public.crm_profiles set lead_id = p_keep where id = w.id;
    elsif public.want_words(w) <> '' then o := o || ('what they want: ' || public.want_words(w)); end if;
  end if;
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if public.lead_source_read(k.source, k.came_from) <> public.lead_source_read(g.source, g.came_from) then o := o || ('source: ' || public.contact_how_word(public.lead_source_read(g.source, g.came_from))); end if;   -- 099: as each one reads, a sales report goal by its words
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  update public.leads set source = case when public.lead_source_read(k.source, k.came_from) is not null then k.source when g.source is null and btrim(k.came_from) = '' then null else public.lead_source_read(g.source, g.came_from) end,   -- 099
    signs = public.lead_signs_in(to_jsonb(k.signs || g.signs)) where id = p_keep;   -- 099
  update public.leads set notes = nt, said = case when btrim(k.said) = '' then g.said else k.said end, came_from = case when btrim(k.came_from) = '' then g.came_from else k.came_from end,
    link = case when btrim(k.link) = '' then g.link else k.link end, told_by = case when btrim(k.told_by) = '' and k.told_by_contact_id is null then g.told_by else k.told_by end,
    told_by_contact_id = case when btrim(k.told_by) = '' or k.told_by_contact_id is not null then coalesce(k.told_by_contact_id, g.told_by_contact_id) else null end,
    place = case when btrim(k.place) = '' then g.place else k.place end, card_doc_id = coalesce(k.card_doc_id, g.card_doc_id),
    lockedon_added_at = least(k.lockedon_added_at, g.lockedon_added_at), became_file_at = least(k.became_file_at, g.became_file_at) where id = p_keep;
  perform public.lead_stamp_connected(p_keep);
  perform public.area_report_mark(p_keep); perform public.area_report_mark(p_go);   -- 086: "Prospective seller" goes with the reports
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'joined', closed_note = 'Joined to the goal you kept, on ' || dt,
    joined = jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'moved', moved, 'kept_before', to_jsonb(k)) where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(k.contact_id));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end
$function$;

do $x$ declare d text := pg_get_functiondef('public.double_plan(text,uuid,uuid)'::regprocedure); a text := $a$s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text;$a$;
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'The next step sentence is not where it was'; end if;
  execute replace(d, a, $b$s := s || (case when exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null and y.source = 'diary' and y.communication_id is not null) then 'Both have a next step. The one you keep stays, and the other stays with its diary entry.' else 'Both have a next step. The one you keep stays, and the other goes in the notes.' end);   -- 109$b$ || E'\n     ');
end $x$;

do $x$ declare f text; d text; a text := 'm.channel not in (''note'', ''sighting'')';
begin
  foreach f in array array['public.lead_tile_json(uuid)', 'public.agent_pipeline(uuid)'] loop
    d := pg_get_functiondef(f::regprocedure);
    if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'The last in touch line of % is not where it was', f; end if;
    execute replace(d, a, a || ' and m.corrects is null and not exists (select 1 from public.crm_communications z where z.corrects = m.id and z.source = ''area_report'') /* 109 */');
  end loop;
end $x$;

create function public.diary_ai_inputs(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m public.crm_communications;
begin
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  return jsonb_build_object('channel', m.channel, 'recorded', to_char(m.created_at at time zone 'Pacific/Auckland', 'FMDay FMDD FMMonth YYYY, FMHH12:MIam'),   -- (R1) so a late note is never called one made at the time
    'days_late', greatest(0, (m.created_at at time zone 'Pacific/Auckland')::date - (m.occurred_at at time zone 'Pacific/Auckland')::date),
    'version', coalesce((select max(version) from public.diary_accounts where communication_id = m.id), 0), 'happened', to_char(m.occurred_at at time zone 'Pacific/Auckland', case when m.day_only then 'FMDay FMDD FMMonth YYYY' else 'FMDay FMDD FMMonth YYYY, FMHH12:MIam' end),
    'words', coalesce(m.summary, ''), 'basis', public.diary_basis(m.id),
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('question', a.question, 'answer', a.answer) order by a.at, a.batch, a.n), '[]'::jsonb) from public.diary_answers a
        where a.communication_id = m.id or a.communication_id in (select c.id from public.crm_communications c where c.corrects = m.id)),   -- (R1)
    'corrections', (select coalesce(jsonb_agg(coalesce(c.summary, '') order by c.created_at, c.id), '[]'::jsonb) from public.crm_communications c where c.corrects = m.id));
end $$;
create function public.diary_account_save(p_id uuid, p_basis text, p_version int, p_body text, p_gaps jsonb, p_flags jsonb, p_model text) returns uuid language plpgsql security definer set search_path = public as $$
declare r uuid;
begin
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || p_id));
  if p_basis is distinct from public.diary_basis(p_id) or p_version is distinct from coalesce((select max(version) from public.diary_accounts where communication_id = p_id), 0) then raise exception 'The entry changed while this was being written'; end if;
  insert into public.diary_accounts (communication_id, version, made_by, model, body, gaps, flags, basis)
  values (p_id, coalesce((select max(version) from public.diary_accounts where communication_id = p_id), 0) + 1, 'ai', p_model, public.diary_words(p_body, 20000), coalesce(p_gaps, '[]'::jsonb), coalesce(p_flags, '[]'::jsonb), p_basis)
  returning id into r;
  return r;
end $$;

do $x$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname ~ '^(agent_)?diary_' or p.proname in ('guard_diary_account', 'guard_diary_entry')) loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f.sig);
    if f.proname ~ '^agent_diary_' then execute format('grant execute on function public.%s to authenticated', f.sig); end if;
    if f.proname in ('diary_ai_inputs', 'diary_account_save') then execute format('grant execute on function public.%s to service_role', f.sig); end if;
  end loop;
end $x$;
  $mig$;
  -- 0. it stops, and says why, when Pipeline views isn't there or any one of the eight functions it replaces isn't the one it was written from
  for fnn in select unnest(array['agent_lead_touch(uuid,jsonb)', 'agent_lead_use_record(uuid,uuid,text)', 'lead_person_join(uuid,uuid,uuid)', 'agent_area_report_sent(uuid,text,boolean)', 'agent_goal_double_join(uuid,uuid,text)', 'double_plan(text,uuid,uuid)', 'lead_tile_json(uuid)', 'agent_pipeline(uuid)']) loop
    x := '';
    begin execute 'alter function public.' || fnn || ' cost 77'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    if coalesce((x like 'A function this migration replaces has changed%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('stops when ' || fnn || ' has changed'); end if;
  end loop;
  begin alter function public.property_ties_follow() rename to rb_diary_gone; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
  if coalesce((x like 'Pipeline views (107 and 108) go live before this one%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('stops when Pipeline views is not there'); end if;
  execute mig;

  -- 1. nothing already there changed
  if coalesce((c0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'pre_diary' - 'day_only' - 'phone_at' - 'corrects' - 'step' - 'clock_off' - 'sent_print')::text, ',' order by m.id), '')) from public.crm_communications m)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every touch is as it was'); end if;
  if coalesce((k0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'offer_id' - 'gone')::text, ',' order by m.id), '')) from public.crm_communication_links m)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every tag is as it was'); end if;
  if coalesce(((select count(*) from public.crm_communications where pre_diary) = t0 and not exists (select 1 from public.crm_communications where not pre_diary)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they are marked from before the diary'); end if;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  if coalesce((f1 @> (f0 - 'agent_lead_touch(uuid,jsonb)' - 'agent_lead_use_record(uuid,uuid,text)' - 'lead_person_join(uuid,uuid,uuid)' - 'agent_area_report_sent(uuid,text,boolean)' - 'agent_goal_double_join(uuid,uuid,text)' - 'double_plan(text,uuid,uuid)' - 'lead_tile_json(uuid)' - 'agent_pipeline(uuid)')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only the eight functions named were changed, in body or grants'); end if;
  if coalesce(((select bool_and(right(f1->>k, -32) = right(f0->>k, -32)) from unnest(array['agent_lead_touch(uuid,jsonb)', 'agent_lead_use_record(uuid,uuid,text)', 'lead_person_join(uuid,uuid,uuid)', 'agent_area_report_sent(uuid,text,boolean)', 'agent_goal_double_join(uuid,uuid,text)', 'double_plan(text,uuid,uuid)', 'lead_tile_json(uuid)', 'agent_pipeline(uuid)']) k)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and those kept their grants'); end if;
  if coalesce(((select count(*) from pg_class c where c.relname in ('diary_tag_changes', 'diary_answers', 'diary_accounts', 'diary_personal', 'crm_communications', 'crm_communication_links') and c.relrowsecurity) = 6), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('row level security on all six'); end if;

  -- 2. who may do what
  for fnn in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'diary\_%' or p.proname like 'agent\_diary\_%' or p.proname in ('guard_diary_account', 'guard_diary_entry')) loop
    if coalesce((not has_function_privilege('anon', fnn, 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(fnn || ' closed to anon'); end if;
    if coalesce((has_function_privilege('authenticated', fnn, 'execute') = (fnn like 'agent\_%')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(fnn || ' for the right role'); end if;
    if coalesce((has_function_privilege('service_role', fnn, 'execute') = (fnn like 'diary\_ai\_inputs(%' or fnn like 'diary\_account\_save(%')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(fnn || ' for the service role only if it needs it'); end if;
  end loop;
  for x in select unnest(array['crm_communications', 'crm_communication_links', 'diary_tag_changes', 'diary_answers', 'diary_accounts', 'diary_personal']) loop
    if coalesce((not has_table_privilege('anon', 'public.' || x, 'select, insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.' || x, 'insert, update, delete, truncate')
      and has_table_privilege('authenticated', 'public.' || x, 'select')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(x || ' is read only to a signed-in person and shut to a visitor'); end if;
    if coalesce((not has_table_privilege('service_role', 'public.' || x, 'insert, update, delete, truncate') and has_table_privilege('service_role', 'public.' || x, 'select')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(x || ' is read only to the service role'); end if;
  end loop;

  -- people and places to tag
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into mary;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ned Sample', 'Rb Ned Sample') returning id into ned;
  insert into public.properties (address) values ('12 Rb Diary Road') returning id into p1;
  insert into public.properties (address) values ('14 Rb Diary Road') returning id into p2;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '12 Rb Diary Road', p1, mary) returning id into l1;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '14 Rb Diary Road', p2, ned) returning id into l2;

  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'call', 'words', 'x')); bad := bad || E'\n' || upper('a stranger adds') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger adds') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_list('{}'); bad := bad || E'\n' || upper('a stranger lists') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger lists') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_get(k1); bad := bad || E'\n' || upper('a stranger reads') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger reads') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_tags(k1, '[]'); bad := bad || E'\n' || upper('a stranger fixes tags') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger fixes tags') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_answer(k1, k1, '[]'); bad := bad || E'\n' || upper('a stranger answers') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger answers') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_personal(k1, k1, 'x'); bad := bad || E'\n' || upper('a stranger adds a personal note') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger adds a personal note') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_account_edit(k1, null, 'x', 'x'); bad := bad || E'\n' || upper('a stranger edits') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger edits') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_account_approve(k1); bad := bad || E'\n' || upper('a stranger approves') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger approves') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_steps(); bad := bad || E'\n' || upper('a stranger sees steps') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger sees steps') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_step_done(k1); bad := bad || E'\n' || upper('a stranger ticks') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger ticks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 3. an entry
  r := public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'meeting', 'words', w, 'at', now() - interval '3 hours', 'source', 'person',
    'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'person', 'id', mary))));
  e1 := (r->>'id')::uuid;
  if coalesce((r->>'words' = w2 and (select summary from public.crm_communications where id = e1) = w2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his words are kept to the space (line endings made alike)'); end if;
  if coalesce((r->>'recorded_at' is not null and (r->>'happened_at')::timestamptz = now() - interval '3 hours' and not (r->>'day_only')::boolean and not (r->>'pre_diary')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('both times kept'); end if;
  if coalesce((jsonb_array_length(r->'tags') = 3 and r->'tags'->0->>'label' = 'Rb Mary Sample' and r->'tags'->1->>'label' = '12 Rb Diary Road'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('three tags, each once'); end if;
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = e1) = 2 and exists (select 1 from public.crm_communication_links where communication_id = e1 and lead_id = l1 and property_id = p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the lead''s tag carries its place'); end if;
  if coalesce(((select last_contacted_at from public.crm_contacts where id = mary) = now() - interval '3 hours'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last contacted moves'); end if;
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'call', 'words', 'something else'));
  if coalesce(((r2->>'id')::uuid = e1 and (r2->>'existing')::boolean and r2->>'words' = w2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same key again is the same entry, untouched'); end if;
  if coalesce(((r2->>'differs')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and says so when the words sent are not the words kept, so the phone never drops them'); end if;
  q := jsonb_build_object('client_key', k1, 'channel', 'meeting', 'words', w, 'at', now() - interval '3 hours', 'source', 'person',
    'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1, 'label', 'named now'), jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'person', 'id', mary)));
  r2 := public.agent_diary_add(q || jsonb_build_object('sent_at', now(), 'phone_at', now()));
  if coalesce((not (r2->>'differs')::boolean and (r2->>'existing')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same thing sent again differs in nothing'); end if;
  if coalesce(((public.agent_diary_add(q || jsonb_build_object('step', jsonb_build_object('title', 'Rb x', 'due_on', nz)))->>'differs')::boolean and (public.agent_diary_add(q || jsonb_build_object('at', now() - interval '1 hour'))->>'differs')::boolean
    and (public.agent_diary_add(q || '{"direction":"in"}')->>'differs')::boolean and (public.agent_diary_add(q || '{"tags":[]}')->>'differs')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a step, a time, a direction or the tags changed since are each said'); end if;
  -- it shows where touches already show
  if coalesce((public.agent_person_get(mary)->'touches' @> jsonb_build_array(jsonb_build_object('id', e1)) and public.agent_lead_get(l1)->'touches' @> jsonb_build_array(jsonb_build_object('id', e1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it is on the person and the lead'); end if;
  -- a day, with no time
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb two days ago', 'on', (nz - 2)::text));
  if coalesce(((r->>'day_only')::boolean and (r->>'days_late')::int = 2 and ((r->>'happened_at')::timestamptz at time zone 'Pacific/Auckland')::date = nz - 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day alone is kept as a day, and shown two days late'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb today', 'on', nz::text));
  if coalesce(((r->>'happened_at')::timestamptz <= now() and (r->>'days_late')::int = 0 and r->>'direction' = 'internal'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('today, at any hour, is not in the future'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb fast clock', 'at', now() + interval '5 minutes', 'at_clock', true, 'phone_at', now() - interval '2 hours'));
  if coalesce(((r->>'happened_at')::timestamptz = now() and (r->>'phone_at')::timestamptz = now() - interval '2 hours'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fast phone clock never dates it ahead; when the phone saved it is kept'); end if;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', now() + interval '50 minutes')); bad := bad || E'\n' || upper('a time he typed is never moved') || ' WAS ALLOWED'; exception when others then if position('That date is in the future' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a time he typed is never moved') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  foreach x in array array['01/02/2026', 'yesterday', '2026-1-2', '20260102'] loop
    begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', x)); bad := bad || E'\n' || upper('a day written ' || x) || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day written ' || x) || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  end loop;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', '2026-01-02T09:00')); bad := bad || E'\n' || upper('a time that does not say where') || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a time that does not say where') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb no time given', 'phone_at', now() - interval '2 days'));
  if coalesce(((r->>'happened_at')::timestamptz = now() - interval '2 days' and (r->>'days_late')::int = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with no time given it is when the phone saved it, not when it got here'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb clock three hours fast', 'at', now() + interval '2 hours', 'at_clock', true, 'phone_at', now() + interval '2 hours', 'sent_at', now() + interval '3 hours'));
  if coalesce(((r->>'happened_at')::timestamptz = now() - interval '1 hour' and (r->>'phone_at')::timestamptz = now() - interval '1 hour' and (r->>'clock_off')::int = -10800), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a phone clock three hours fast is put right, and said'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb typed time', 'at', now() - interval '5 hours', 'sent_at', now() + interval '3 hours'));
  if coalesce(((r->>'happened_at')::timestamptz = now() - interval '5 hours'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a time he typed is his, whatever the clock'); end if;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', (nz + 1)::text)); bad := bad || E'\n' || upper('tomorrow') || ' WAS ALLOWED'; exception when others then if position('That date is in the future' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tomorrow') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', now() + interval '2 hours')); bad := bad || E'\n' || upper('two hours on') || ' WAS ALLOWED'; exception when others then if position('That date is in the future' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two hours on') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', '2026-02-31')); bad := bad || E'\n' || upper('a date that isn''t') || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a date that isn''t') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', E' \n ')); bad := bad || E'\n' || upper('an empty note') || ' WAS ALLOWED'; exception when others then if position('Write a few words first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an empty note') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'pigeon', 'words', 'x')); bad := bad || E'\n' || upper('an unknown way') || ' WAS ALLOWED'; exception when others then if position('Choose how' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an unknown way') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', repeat('x', 20001))); bad := bad || E'\n' || upper('too long is refused, not cut') || ' WAS ALLOWED'; exception when others then if position('That is too long (20000 characters at most)' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('too long is refused, not cut') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('channel', 'call', 'words', 'x')); bad := bad || E'\n' || upper('no key') || ' WAS ALLOWED'; exception when others then if position('The entry needs its own key' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no key') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call'));
  if coalesce((r->>'words' = ''), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one tap with no words is fine for a call'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'meeting', 'words', 'Rb photo', 'files', jsonb_build_array(k2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary))));
  if coalesce((r->'files'->0->>'key' = k2::text and r->'files'->0->'id' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a photo still on the phone shows as not here yet'); end if;

  -- 4. nobody changes or deletes an entry: not Tim, not the table's owner
  begin execute format('update public.crm_communications set summary = ''changed'' where id = %L', e1); bad := bad || E'\n' || upper('the words') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set occurred_at = now() where id = %L', e1); bad := bad || E'\n' || upper('when it happened') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('when it happened') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set created_at = now() - interval ''1 day'' where id = %L', e1); bad := bad || E'\n' || upper('when it was recorded') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('when it was recorded') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communications where id = %L', e1); bad := bad || E'\n' || upper('deleting it') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleting it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  -- (emptying is tried on one of 109's own new tables, never on the real one; the real one's guard is the same function, looked up)
  begin execute 'truncate public.diary_answers'; bad := bad || E'\n' || upper('emptying a table') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('emptying a table') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(((select g.tgenabled = 'O' and g.tgfoid = 'public.no_change()'::regprocedure and pg_get_triggerdef(g.oid) like '%BEFORE TRUNCATE ON public.crm_communications%' from pg_trigger g where g.tgrelid = 'public.crm_communications'::regclass and g.tgname = 'crm_communications_no_truncate')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the entries table cannot be emptied'); end if;
  set local role authenticated;
  begin execute format('update public.crm_communications set summary = ''changed'' where id = %L', e1); bad := bad || E'\n' || upper('Tim, straight at the table') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim, straight at the table') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute 'insert into public.crm_communications (channel, summary) values (''call'', ''forged'')'; bad := bad || E'\n' || upper('Tim, a row with his own dates') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim, a row with his own dates') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communication_links where communication_id = %L', e1); bad := bad || E'\n' || upper('Tim, a tag straight off') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim, a tag straight off') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  select count(*) into n from public.crm_communications where id = e1; if coalesce((n = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim can read it'); end if;
  reset role; set local role service_role;
  begin execute 'insert into public.crm_communications (channel, summary, created_at) values (''call'', ''forged'', now() - interval ''1 year'')'; bad := bad || E'\n' || upper('the service role, a row with its own dates') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the service role, a row with its own dates') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set summary = ''x'' where id = %L', e1); bad := bad || E'\n' || upper('the service role, the words') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the service role, the words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communication_links set contact_id = null, gone = ''{"person":"x"}'' where communication_id = %L', e1); bad := bad || E'\n' || upper('the service role, a tag') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the service role, a tag') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('insert into public.diary_accounts (communication_id, version, made_by, body, basis, approved_at, approved_by) values (%L, 1, ''ai'', ''x'', ''x'', now(), ''x'')', e1); bad := bad || E'\n' || upper('the service role, an account already approved') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the service role, an account already approved') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  reset role;
  begin execute format('insert into public.diary_accounts (communication_id, version, made_by, body, basis, approved_at, approved_by) values (%L, 1, ''ai'', ''x'', ''x'', now(), ''x'')', e1); bad := bad || E'\n' || upper('even the owner, an account already approved') || ' WAS ALLOWED'; exception when others then if position('only be approved, once' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('even the owner, an account already approved') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.crm_communications (channel, summary, created_at) values ('note', 'Rb owner forged', now() - interval '1 year') returning id into e5;
  if coalesce(((select created_at = now() and not pre_diary from public.crm_communications where id = e5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('recorded is when it reached here, whoever writes it'); end if;
  set local role authenticated;
  perform set_config('request.jwt.claims', stranger, true);
  select count(*) into n from public.crm_communications; if coalesce((n = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a signed-in stranger reads no entry'); end if;
  select count(*) into n from public.diary_personal; if coalesce((n = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor a personal note'); end if;
  reset role;
  perform set_config('request.jwt.claims', agent, true);

  -- 5. a correction is a new entry, always linked to the first
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb it was 610, not 600', 'corrects', e1)); e2 := (r->>'id')::uuid;
  if coalesce(((r->>'corrects')::uuid = e1 and jsonb_array_length(r->'tags') = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction takes the first entry''s tags'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb and it was Tuesday', 'corrects', e2, 'tags', '[]'::jsonb));
  if coalesce(((r->>'corrects')::uuid = e1 and jsonb_array_length(r->'tags') = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction of a correction goes to the first'); end if;
  r := public.agent_diary_get(e1);
  if coalesce((jsonb_array_length(r->'corrections') = 2 and r->>'words' = w2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first shows both, and its words stand'); end if;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'x', 'corrects', gen_random_uuid())); bad := bad || E'\n' || upper('correcting nothing') || ' WAS ALLOWED'; exception when others then if position('The entry to correct is not there' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('correcting nothing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'corrects', e1)); bad := bad || E'\n' || upper('an empty correction') || ' WAS ALLOWED'; exception when others then if position('Write a few words first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an empty correction') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 6. tags can be put right, and what they were is kept
  r := public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned), jsonb_build_object('kind', 'property', 'id', p2)));
  if coalesce((jsonb_array_length(r->'tags') = 2 and r->'tags'->0->>'label' = 'Rb Ned Sample' and r->>'words' = w2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tags fixed, words not'); end if;
  if coalesce(((select jsonb_array_length(before) = 3 and jsonb_array_length(after) = 2 and before->0->>'label' = 'Rb Mary Sample' from public.diary_tag_changes where communication_id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fix is kept, with the names'); end if;
  begin perform public.agent_diary_tags(e1, null); bad := bad || E'\n' || upper('no list at all') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no list at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p2), jsonb_build_object('kind', 'person', 'id', ned)));
  if coalesce(((select count(*) from public.diary_tag_changes where communication_id = e1) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same tags again is no change'); end if;
  begin perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', gen_random_uuid()))); bad := bad || E'\n' || upper('a person who isn''t there') || ' WAS ALLOWED'; exception when others then if position('One of those has been removed. Choose again' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a person who isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_tags(e1, '[{"kind":"dog","id":"x"}]'); bad := bad || E'\n' || upper('an unknown kind') || ' WAS ALLOWED'; exception when others then if position('Choose who or where from the list' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an unknown kind') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.diary_tag_changes set by = ''x'' where communication_id = %L', e1); bad := bad || E'\n' || upper('the kept fix') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the kept fix') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 7. two leads at one place, and touches logged the old way
  perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'lead', 'id', l2), jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'person', 'id', ned)));
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = e1) = 4 and jsonb_array_length(public.agent_diary_get(e1)->'tags') = 5), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two leads, two people and a place'); end if;
  r := public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'summary', E'Rb line one\nline two', 'client_key', k2, 'at', (nz - 1)::text));
  if coalesce((r->>'summary' = E'Rb line one\nline two' and (r->>'day_only')::boolean and (public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'summary', 'x', 'client_key', k2))->>'id') = r->>'id'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the lead page''s touch keeps its lines, a day as a day, and one key makes one entry'); end if;
  begin perform public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'at', now() + interval '23 hours')); bad := bad || E'\n' || upper('a touch tomorrow') || ' WAS ALLOWED'; exception when others then if position('That date is in the future' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a touch tomorrow') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'contact_id', mary)); bad := bad || E'\n' || upper('a touch with someone not on the lead') || ' WAS ALLOWED'; exception when others then if position('That person is not on this goal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a touch with someone not on the lead') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_lead_touch(l2, '{"channel":"call","summary":"Rb old way"}'); e3 := (r->>'id')::uuid;
  if coalesce(((public.agent_diary_get(e3)->'tags') @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l2), jsonb_build_object('kind', 'person', 'id', ned), jsonb_build_object('kind', 'property', 'id', p2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a touch from the lead page is a diary entry'); end if;
  begin execute format('update public.crm_communications set summary = ''changed'' where id = %L', e3); bad := bad || E'\n' || upper('and is locked too') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and is locked too') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 8. the list
  r := public.agent_diary_list('{"q":"rb old"}');
  if coalesce((jsonb_array_length(r->'entries') = 1 and (r->'entries'->0->>'id')::uuid = e3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every word is searched for'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_list('{"q":"100% sure_she"}')->'entries') = 1 and jsonb_array_length(public.agent_diary_list('{"q":"sureXshe"}')->'entries') = 0 and jsonb_array_length(public.agent_diary_list('{"q":"rb%way"}')->'entries') = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a % or _ is only itself'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_list('{"q":"ned sample old"}')->'entries') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('names on the tags are searched too'); end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(public.agent_diary_list('{"filter":"calls","limit":100}')->'entries') z where z->>'channel' <> 'call')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('calls only'); end if;
  r := public.agent_diary_list(jsonb_build_object('property', p2));
  if coalesce((r->'entries' @> jsonb_build_array(jsonb_build_object('id', e1), jsonb_build_object('id', e3))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a property has its leads'' entries'); end if;
  if coalesce(((select count(distinct z->>'id') from (select jsonb_array_elements(public.agent_diary_list(jsonb_build_object('person', ned))->'entries') z) q) = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a person has theirs'); end if;
  begin perform public.agent_diary_list('{"person":"nonsense"}'); bad := bad || E'\n' || upper('a list for nobody is never everybody''s') || ' WAS ALLOWED'; exception when others then if position('Choose who or where from the list' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a list for nobody is never everybody''s') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_list('{"q":"rb","limit":2}');
  r2 := public.agent_diary_list(jsonb_build_object('q', 'rb', 'limit', 100, 'before', jsonb_build_object('at', r->'entries'->1->'happened_at', 'id', r->'entries'->1->'id')));
  if coalesce(((r->>'more')::boolean and jsonb_array_length(r->'entries') = 2 and jsonb_array_length(r2->'entries') + 2 = jsonb_array_length(public.agent_diary_list('{"q":"rb","limit":100}')->'entries')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next page starts where the last stopped, missing none'); end if;

  -- 9. next steps
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step one', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1)), 'step', jsonb_build_object('title', 'Rb ring back', 'due_on', nz + 1)));
  if coalesce((r->'step'->>'title' = 'Rb ring back' and exists (select 1 from public.crm_tasks where lead_id = l1 and title = 'Rb ring back' and done_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a lead with none takes it as its next step'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step two', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'person', 'id', mary)), 'step', jsonb_build_object('title', 'Rb post the forms', 'due_on', nz + 2)));
  if coalesce(((select title from public.crm_tasks where lead_id = l1 and done_at is null) = 'Rb ring back'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the lead''s own next step is never written over'); end if;
  perform public.agent_lead_step(l1, jsonb_build_object('title', 'Rb book photographer', 'due_on', nz + 30));
  if coalesce(((select x.j->>'title' = 'Rb ring back' and x.j->>'due_on' = (nz + 1)::text and (x.j->>'changed')::boolean and x.j->'done_at' = 'null'::jsonb from (select public.agent_diary_list('{"q":"Rb step one"}')->'entries'->0->'step' j) x)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing the lead''s step leaves the entry as he wrote it'); end if;
  perform public.agent_lead_step(l1, '{"done":true}');
  if coalesce(((select x.j->>'title' = 'Rb ring back' and x.j->'done_at' = 'null'::jsonb from (select public.agent_diary_list('{"q":"Rb step one"}')->'entries'->0->'step' j) x)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('ticking off the step that took its place does not say this one was done'); end if;
  r2 := public.agent_diary_steps();
  if coalesce(((select count(*) from jsonb_array_elements(r2) z where z->>'title' = 'Rb post the forms' and z->>'entry_id' = r->>'id') = 1 and not r2 @> '[{"title":"Rb ring back"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the second is kept beside its entry'); end if;
  r2 := public.agent_diary_step_done((r->'step'->>'id')::uuid);
  if coalesce((not r2 @> '[{"title":"Rb post the forms"}]' and public.agent_diary_get((r->>'id')::uuid)->'step'->>'done_at' is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('ticked off'); end if;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'x', 'step', '{"title":"Ring"}'::jsonb)); bad := bad || E'\n' || upper('a step with no day') || ' WAS ALLOWED'; exception when others then if position('Choose the day' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a step with no day') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 10. guiding questions, the account, and personal matters
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"At her kitchen table, about 610"},{"question":"Who else was there?","answer":""}]');
  if coalesce((jsonb_array_length(r->'answers') = 2 and r->'answers'->0->>'answer' = 'At her kitchen table, about 610' and r->'answers'->1->>'answer' = ''), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('answers kept in his words, a skip as a skip'); end if;
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"Somewhere else"}]');
  if coalesce((jsonb_array_length(r->'answers') = 2 and (r->>'differs')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same save twice is kept once, and says when these are not those'); end if;
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"At her kitchen table, about 610"},{"question":"Who else was there?","answer":""}]');
  if coalesce((not (r->>'differs')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the very same save differs in nothing'); end if;
  begin perform public.agent_diary_answer(e2, b1, '[{"question":"Q","answer":"A"}]'); bad := bad || E'\n' || upper('a key used elsewhere') || ' WAS ALLOWED'; exception when others then if position('Those answers are on another entry' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a key used elsewhere') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.diary_answers set answer = ''x'' where communication_id = %L', e1); bad := bad || E'\n' || upper('an answer') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an answer') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_personal(e1, pk, 'Rb private: I was tired'); r := public.agent_diary_personal(e1, pk, 'Rb private: I was tired');
  if coalesce((jsonb_array_length(r->'personal') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a personal note, once'); end if;
  begin execute format('delete from public.diary_personal where communication_id = %L', e1); bad := bad || E'\n' || upper('a personal note') || ' WAS ALLOWED'; exception when others then if position('cannot be changed or deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a personal note') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce((not public.agent_diary_list('{"q":"rb private"}')::text ilike '%tired%' and jsonb_array_length(public.agent_diary_list('{"q":"tired"}')->'entries') = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a personal note is never in the list or its search'); end if;
  r2 := public.diary_ai_inputs(e1);
  if coalesce((r2::text not ilike '%tired%' and r2::text not ilike '%Rb Ned%' and r2->>'words' = w2 and jsonb_array_length(r2->'corrections') = 2 and jsonb_array_length(r2->'answers') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the AI is given his words, answers and corrections; no personal note, no names from the tags'); end if;
  if coalesce((r2->>'recorded' is not null and (r2->>'version')::int = 0 and (r2->>'days_late')::int = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and when it was recorded'); end if;
  a1 := public.diary_account_save(e1, r2->>'basis', 0, 'Rb account one 620.', '["The time was not recorded"]', '[{"kind":"word","find":"620","text":"a"},{"kind":"word","find":"Trevor","text":"b"},{"kind":"not","text":"c"},{"kind":"say","text":"d"},{"kind":"left","find":"my way","text":"e"},{"kind":"left","find":"the roof leaks","text":"f"}]', 'rb-model');
  r := public.agent_diary_get(e1);
  if coalesce(((r->>'to_approve')::boolean and r->'approved_at' = 'null'::jsonb and r->'versions'->0->>'made_by' = 'ai' and r->'versions'->0->'gaps'->>0 = 'The time was not recorded'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the AI''s version waits, and counts for nothing yet'); end if;
  if coalesce((public.agent_diary_list('{"filter":"to_approve"}')->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and (public.agent_diary_list('{}')->>'to_approve')::int >= 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it is under To approve'); end if;
  begin perform public.agent_diary_account_edit(e1, null, 'Mine', r->>'basis'); bad := bad || E'\n' || upper('editing what he hasn''t seen') || ' WAS ALLOWED'; exception when others then if position('There is a newer version. Open it and try again' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('editing what he hasn''t seen') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_account_edit(e1, a1, 'Mine', null); bad := bad || E'\n' || upper('an edit that does not say what he had seen') || ' WAS ALLOWED'; exception when others then if position('Open the entry again, then save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an edit that does not say what he had seen') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_account_edit(e1, a1, E'Rb account 620, my way.\n', r->>'basis'); a2 := (r->'versions'->0->>'id')::uuid;
  if coalesce((jsonb_array_length(r->'versions') = 2 and r->'versions'->0->>'made_by' = 'tim' and r->'versions'->1->>'body' = 'Rb account one 620.'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his edit is a new version, the first is kept'); end if;
  if coalesce(((select string_agg(z->>'text', '') from jsonb_array_elements(r->'versions'->0->'flags') z) = 'acdf'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his edit settles a word he took out and a thing he put in; every other warning stays'); end if;
  begin perform public.diary_account_save(e1, r2->>'basis', 1, 'Late', '[]', '[]', 'm'); bad := bad || E'\n' || upper('an AI version on top of his own') || ' WAS ALLOWED'; exception when others then if position('The entry changed while this was being written' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an AI version on top of his own') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_account_approve(a1); bad := bad || E'\n' || upper('approving the old one') || ' WAS ALLOWED'; exception when others then if position('There is a newer version. Open it and try again' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving the old one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"What next?","answer":"I will ring"}]');
  begin perform public.agent_diary_account_approve(a2); bad := bad || E'\n' || upper('approving after adding to it') || ' WAS ALLOWED'; exception when others then if position('You have added to this entry' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving after adding to it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.diary_account_save(e1, r2->>'basis', 2, 'Late', '[]', '[]', 'm'); bad := bad || E'\n' || upper('an AI version from old words') || ' WAS ALLOWED'; exception when others then if position('The entry changed while this was being written' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an AI version from old words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  x := r->>'basis'; r := public.agent_diary_account_edit(e1, a2, 'Rb account 620, my way!', x); a2 := (r->'versions'->0->>'id')::uuid;
  if coalesce(((r->'versions'->0->>'stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an edit begun before words were added is out of date, not covered'); end if;
  begin perform public.agent_diary_account_approve(a2); bad := bad || E'\n' || upper('approving that edit') || ' WAS ALLOWED'; exception when others then if position('You have added to this entry' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving that edit') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_account_edit(e1, a2, 'Rb account 620, my way!', r->>'basis'); if coalesce((jsonb_array_length(r->'versions') = 4 and not (r->'versions'->0->>'stale')::boolean and jsonb_array_length(r->'versions'->0->'flags') = 4), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same text again, having seen them, is his word that it stands, with every warning'); end if; a2 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_account_edit(e1, a2, 'Rb account, final.', r->>'basis'); a2 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_account_approve(a2);
  if coalesce((not (r->>'to_approve')::boolean and r->'approved_at' <> 'null'::jsonb and r->'versions'->0->'approved_at' <> 'null'::jsonb and r->'versions'->1->'approved_at' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approved, that version only, with its time'); end if;
  x := r->>'approved_at'; if coalesce((public.agent_diary_account_approve(a2)->>'approved_at' = x), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving twice keeps the first time'); end if;
  if coalesce((not (public.agent_diary_get(e1)->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approved and up to date'); end if;
  perform public.agent_diary_answer(e2, gen_random_uuid(), '[{"question":"Who?","answer":"Rb not Mary but Joan"}]');
  if coalesce(((public.agent_diary_get(e1)->>'approved_stale')::boolean and public.diary_ai_inputs(e1)::text like '%Rb not Mary but Joan%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an answer on a correction reaches the first entry: its account is out of date, and the AI reads it'); end if;
  begin execute format('update public.diary_accounts set body = ''x'' where id = %L', a2); bad := bad || E'\n' || upper('an approved account') || ' WAS ALLOWED'; exception when others then if position('only be approved, once' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an approved account') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.diary_accounts set approved_at = null, approved_by = null where id = %L', a2); bad := bad || E'\n' || upper('taking an approval back') || ' WAS ALLOWED'; exception when others then if position('only be approved, once' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taking an approval back') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.diary_accounts set body = ''x'', approved_at = now(), approved_by = ''x'' where id = %L', a1); bad := bad || E'\n' || upper('changing it while approving') || ' WAS ALLOWED'; exception when others then if position('only be approved, once' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing it while approving') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.diary_accounts where id = %L', a1); bad := bad || E'\n' || upper('an old version') || ' WAS ALLOWED'; exception when others then if position('only be approved, once' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old version') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 11. joining two people, and "use that record"
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary S', 'Rb Mary S') returning id into dup;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb with the double', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup)))); e4 := (r->>'id')::uuid;
  perform public.lead_person_join(l1, dup, mary);
  if coalesce((public.agent_diary_get(e4)->'tags'->0->>'id' = mary::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry follows a joined person'); end if;
  update public.crm_contacts set archived_at = now() where id = dup;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb from the phone after', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup), jsonb_build_object('kind', 'person', 'id', mary))));
  if coalesce((jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = mary::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note from the phone finds the kept person, once'); end if;

  -- a double on two leads, joined from one: that lead's entries go to the kept person
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary T', 'Rb Mary T') returning id into dup;
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb somewhere', dup) returning id into l3;
  insert into public.lead_people (lead_id, contact_id, part) select l3, dup, part from public.lead_people limit 0;
  insert into public.person_links (source, source_id, contact_id, matched_by) values ('lead', l3, dup, 'tim') on conflict do nothing;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb double on two leads', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup), jsonb_build_object('kind', 'lead', 'id', l1)))); e6 := (r->>'id')::uuid;
  perform public.lead_person_join(l1, dup, mary);
  if coalesce((exists (select 1 from public.crm_communication_links where communication_id = e6 and contact_id = mary) and not exists (select 1 from public.crm_communication_links where communication_id = e6 and contact_id = dup)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a lead''s entries follow a double joined on it, whatever else the double is on'); end if;
  -- "use that record": every entry about the old place goes to the kept one, once
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values ('33 Rb Diary Street', true) returning id into p3;
  insert into public.properties (address, profile_only) values ('33 Rb Diary Street, Dunedin', true) returning id into p4;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '33 Rb Diary Street', p3, mary) returning id into l4;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb place only', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3)))); e5 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both places', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3), jsonb_build_object('kind', 'property', 'id', p4)))); e6 := (r->>'id')::uuid;
  perform public.agent_lead_use_record(l4, p4, (select address from public.properties where id = p4));
  if coalesce((public.agent_diary_get(e5)->'tags'->0->>'id' = p4::text and jsonb_array_length(public.agent_diary_get(e6)->'tags') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('entries about the place alone go with it, and one about both keeps one tag'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb sent after the swap', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3))));
  if coalesce((r->'tags'->0->>'id' = p4::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a note still on the phone then follows it'); end if;

  -- 11b. an area report marked sent, then "Not sent after all" (086): the entry stays, with that under it
  select count(*) into n from public.crm_communications; select last_contacted_at::text into x from public.crm_contacts where id = mary;
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', mary, l4, p4, 'lead', false, 'ready', 'rb-diary', repeat('ab', 32)) returning id into g1;
  perform public.agent_area_report_sent(g1, 'text'); perform public.agent_area_report_sent(g1, 'text');
  select sent_touch into e5 from public.area_reports where id = g1; r := public.agent_diary_get(e5);
  if coalesce(((select count(*) from public.crm_communications) = n + 1 and r->>'channel' = 'sms' and r->>'source' = 'area_report' and r->>'words' like 'Sent an area report: %' and not (r->>'pre_diary')::boolean and jsonb_array_length(r->'tags') = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an area report sent is one entry, about the lead, the person and the place'); end if;
  if coalesce(((select last_contacted_at::text from public.crm_contacts where id = mary) is distinct from x and (select prospective_seller_at is not null from public.leads where id = l4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and counts as a contact, and marks the lead'); end if;
  perform public.agent_area_report_sent(g1, null, false); r2 := public.agent_diary_get(e5);
  if coalesce((r2->>'words' = r->>'words' and r2->'happened_at' = r->'happened_at' and jsonb_array_length(r2->'corrections') = 1 and r2->'corrections'->0->>'words' = 'Not sent after all.'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not sent after all: the entry stays as it was, and says so under it'); end if;
  if coalesce(((select public.agent_diary_get((r2->'corrections'->0->>'id')::uuid)->'tags') = r->'tags' and (select count(*) from public.crm_communications) = n + 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the correction is about the same people and places'); end if;
  if coalesce(((select last_contacted_at::text from public.crm_contacts where id = mary) is not distinct from x and (select prospective_seller_at is null from public.leads where id = l4) and (select status = 'ready' and sent_at is null and sent_touch is null from public.area_reports where id = g1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the last contact, the lead''s mark and the report go back as before'); end if;
  perform public.agent_area_report_sent(g1, null, false);
  if coalesce(((select count(*) from public.crm_communications) = n + 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a second tap adds nothing'); end if;
  perform public.agent_area_report_sent(g1, 'email'); select sent_touch into e6 from public.area_reports where id = g1;
  if coalesce((e6 <> e5 and (select count(*) from public.crm_communications) = n + 3 and jsonb_array_length(public.agent_diary_get(e6)->'corrections') = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent for real later is an entry of its own'); end if;
  perform public.agent_diary_tags(e6, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p4))); perform public.agent_area_report_sent(g1, null, false);
  if coalesce(((select public.agent_diary_get((public.agent_diary_get(e6)->'corrections'->0->>'id')::uuid)->'tags') = public.agent_diary_get(e6)->'tags' and jsonb_array_length(public.agent_diary_get(e6)->'tags') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tags he put right first are the ones it takes'); end if;
  -- the correction also takes an offer's tag, and the names of anyone removed since
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Olive Sample', 'Rb Olive Sample') returning id into dup;
  insert into public.property_offers (property_id) values (p4) returning id into g2;
  perform public.agent_area_report_sent(g1, 'text'); select sent_touch into e6 from public.area_reports where id = g1;
  perform public.agent_diary_tags(e6, jsonb_build_array(jsonb_build_object('kind', 'offer', 'id', g2), jsonb_build_object('kind', 'person', 'id', dup))); delete from public.crm_contacts where id = dup;
  perform public.agent_area_report_sent(g1, null, false); r := public.agent_diary_get(e6);
  if coalesce((public.agent_diary_get((r->'corrections'->0->>'id')::uuid)->'tags' = r->'tags' and r->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'offer', 'id', g2), jsonb_build_object('kind', 'person', 'label', 'Rb Olive Sample', 'removed', true))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the correction carries an offer''s tag and the name of someone removed'); end if;
  perform set_config('request.jwt.claims', stranger, true); begin perform public.agent_area_report_sent(g1, 'text'); bad := bad || E'\n' || upper('a stranger marking a report sent') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger marking a report sent') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; perform set_config('request.jwt.claims', agent, true);

  -- 11c. the check for doubles (097): what is joined there is joined in the diary too, and an entry about both keeps one tag
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j1; insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j2;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both goals', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'lead', 'id', j2)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the goal that goes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'person', 'id', mary)))); x2 := (r->>'id')::uuid;
  if coalesce((public.agent_goal_double_join(j1, j2, public.agent_double_get('goal', j1, j2)->>'seen')->>'state' = 'joined'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two goals one entry names can be joined'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = j1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the entry then names the one kept, once'); end if;
  if coalesce((public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'person', 'id', mary)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry about the one that went is about the one kept'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb goal from the phone after', 'step', jsonb_build_object('title', 'Rb ring back', 'due_on', nz + 1), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'lead', 'id', j1))));
  if coalesce((jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = j1::text and exists (select 1 from public.crm_tasks t where t.lead_id = j1 and t.communication_id = (r->>'id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note still on the phone finds the goal kept, with its next step'); end if;
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values ('35 Rb Diary Street, Dunedin', false) returning id into h1; insert into public.properties (address, profile_only) values ('35 Rb Diary St, Dunedin', false) returning id into h2;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both homes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h2)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the home that goes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2), jsonb_build_object('kind', 'person', 'id', mary)))); x2 := (r->>'id')::uuid;
  if coalesce((public.agent_home_double_join(h1, h2, public.agent_double_get('home', h1, h2)->>'seen')->>'state' = 'joined'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two homes one entry names can be joined'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = h1::text and not (public.agent_diary_get(x1)->'tags'->0->>'removed')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the entry then names the home kept, once, and nothing removed'); end if;
  if coalesce((public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'person', 'id', mary)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry about the home that went is about the one kept'); end if;
  if coalesce((not exists (select 1 from public.crm_communication_links where property_id = h2 or lead_id = j2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no tag is left on a home or goal that went'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb home from the phone after', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2))));
  if coalesce((jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = h1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note still on the phone finds the home kept'); end if;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into du2;
  insert into public.crm_contact_methods (contact_id, kind, value) values (mary, 'mobile', '021 000 0777'), (du2, 'mobile', '021 000 0777');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both people', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'person', 'id', du2)))); x1 := (r->>'id')::uuid;
  if coalesce((public.agent_person_double_join(mary, du2, public.agent_double_get('person', mary, du2)->>'seen')->>'state' = 'joined'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two people one entry names can be joined'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = mary::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the entry then names the person kept, once'); end if;
  if coalesce(((select bool_and(public.double_strangers(k.kind, k.id) = '') from (values ('person', mary), ('home', h1), ('goal', j1)) k(kind, id))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the check for doubles knows every place the diary keeps a record''s id'); end if;

  -- a diary step on the goal that goes, when the goal kept has a step of its own: it stays beside its entry and in Needs you
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j3;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step on the one that goes', 'step', jsonb_build_object('title', 'Rb second step', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j3)))); x1 := (r->>'id')::uuid;
  if coalesce(((select t.lead_id = j3 from public.crm_tasks t where t.communication_id = x1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the step is the goal''s to begin with'); end if;
  if coalesce((public.agent_double_get('goal', j1, j3)::text like '%the other stays with its diary entry.%' and public.agent_double_get('goal', j1, j3)::text not like '%goes in the notes%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('he is told so before he joins them'); end if;
  if coalesce((public.agent_goal_double_join(j1, j3, public.agent_double_get('goal', j1, j3)->>'seen')->>'state' = 'joined'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a second goal joined, each with a step'); end if;
  if coalesce(((select t.lead_id is null and t.done_at is null from public.crm_tasks t where t.communication_id = x1) and public.agent_diary_steps()::text like '%Rb second step%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its step is still open, in Needs you'); end if;
  if coalesce(((select notes not like '%Rb second step%' from public.leads where id = j1) and (select count(*) from public.crm_tasks t where t.lead_id = j1 and t.done_at is null) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not copied into the notes, and the goal kept has one step'); end if;
  -- "use that record" where somebody else is still at the old place: it stays a place of its own
  insert into public.properties (address, profile_only) values ('37 Rb Diary Street', true) returning id into h1; insert into public.properties (address, profile_only) values ('37 Rb Diary Street, Dunedin', true) returning id into h2;
  update public.properties set replaced_by = h2 where id = h1;   -- a pointer left from before
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '37 Rb Diary Street', h1, mary) returning id into j2;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Quin Sample', 'Rb Quin Sample') returning id into du2;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values (du2, h1, 'owner', true, 'relab_tim');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb Quin at the first place', 'step', jsonb_build_object('title', 'Rb ring Quin', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h1)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the lead at the first place', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1)))); x2 := (r->>'id')::uuid;
  perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb first step there', 'step', jsonb_build_object('title', 'Rb first', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1))));
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb next step there', 'step', jsonb_build_object('title', 'Rb next', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1)))); e6 := (r->>'id')::uuid;
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', mary, j2, h1, 'lead', false, 'ready', 'rb-diary2', repeat('ac', 32)) returning id into g1;
  perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  if coalesce((public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1)) and (select t.property_id = h1 from public.crm_tasks t where t.communication_id = x1) and (select address <> '' and replaced_by is null from public.properties where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else''s entry stays at the old place'); end if;
  if coalesce((public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2), jsonb_build_object('kind', 'lead', 'id', j2)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the lead''s own goes with the lead'); end if;
  if coalesce(((select bool_and(t.property_id = h2) from public.crm_tasks t where t.communication_id = e6 or t.lead_id = j2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its steps too, the lead''s own and the one kept beside its entry'); end if;
  -- the same when the old place's address was cleared first
  update public.leads set property_id = h1 where id = j2; update public.properties set address = '' where id = h1; perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  if coalesce((public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1)) and (select replaced_by is null from public.properties where id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else''s entry stays there even when its address was cleared'); end if;
  update public.properties set address = '37 Rb Diary Street' where id = h1;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb first place later', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1))));
  if coalesce((r->'tags'->0->>'id' = h1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new note about the old place is about the old place'); end if;
  -- once nobody is there it is let go, and a report made for the lead back then files its entry on the place kept
  update public.crm_property_links set is_current = false where property_id = h1; update public.leads set property_id = h1 where id = j2; perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  if coalesce(((select address = '' and replaced_by = h2 from public.properties where id = h1) and public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2)) and (select t.property_id = h2 from public.crm_tasks t where t.communication_id = x1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('let go, everything about it is about the one kept, steps too'); end if;
  perform public.agent_area_report_sent(g1, 'text');
  if coalesce((public.agent_diary_get((select sent_touch from public.area_reports where id = g1))->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2)) and not exists (select 1 from public.crm_communication_links where property_id = h1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a report made before that is filed there too'); end if;
  -- a place that is in use again is itself, whatever once pointed on from it; and the place kept never points on
  update public.properties set address = '37 Rb Diary Street' where id = h1;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb back in use', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1))));
  if coalesce((r->'tags'->0->>'id' = h1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a place given its address back is itself again'); end if;
  insert into public.properties (address, profile_only) values ('37 Rb Diary Street, Dunedin 9010', true) returning id into h3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '37 Rb Diary Street, Dunedin 9010', h3, mary) returning id into j3;
  perform public.agent_lead_use_record(j3, h1, (select address from public.properties where id = h1));
  if coalesce(((select replaced_by is null from public.properties where id = h1) and (select replaced_by = h1 from public.properties where id = h3)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and kept by a later swap, it points nowhere'); end if;

  -- 11d. "last in touch" on a lead's tile and on the map: a report not sent after all, and a correction, are not contacts
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ivy Sample', 'Rb Ivy Sample') returning id into du2;
  insert into public.properties (address, stage) values ('60 Rb Diary Road', 'appraisal') returning id into h3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '60 Rb Diary Road', h3, du2) returning id into j3;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb rang Ivy', 'at', now() - interval '9 days', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j3), jsonb_build_object('kind', 'property', 'id', h3)))); e6 := (r->>'id')::uuid;
  select x.occurred_at into tw from public.crm_communications x where x.id = e6;
  if coalesce(((public.lead_tile_json(j3)->>'last_touch')::timestamptz = tw and (select (z->>'last_touch')::timestamptz = tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last in touch is the call'); end if;
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', du2, j3, h3, 'lead', false, 'ready', 'rb-diary3', repeat('ad', 32)) returning id into g1;
  perform public.agent_area_report_sent(g1, 'text');
  if coalesce(((public.lead_tile_json(j3)->>'last_touch')::timestamptz > tw and (select (z->>'last_touch')::timestamptz > tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a report sent is'); end if;
  perform public.agent_area_report_sent(g1, null, false);
  perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb it was Ivy''s brother', 'corrects', e6));
  if coalesce(((public.lead_tile_json(j3)->>'last_touch')::timestamptz = tw and (select (z->>'last_touch')::timestamptz = tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not sent after all, it is the call again, and a correction made now is not one'); end if;

  -- 11e. a meeting saved with Contact chips (101) is an entry: locked, with its chips, and 101's own ways of working on it still work
  r := public.agent_met_save(jsonb_build_object('client_key', k3, 'how', 'Event', 'who', 'Neighbour', 'sit', jsonb_build_array('Rb thinking of moving'), 'name', 'Rb Una Sample', 'phone', '021 555 0142', 'address', '70 Rb Diary Road', 'owns', true, 'note', 'Rb likes the garden', 'run', '{"kind":"event","name":"Rb School Fair"}'::jsonb));
  m1 := (r->>'id')::uuid; x1 := (r->>'contact_id')::uuid; x2 := (r->>'property_id')::uuid;
  if coalesce((not (r->>'already_saved')::boolean and r->>'potential_seller' = 'true' and x1 is not null and x2 is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a meeting saves with the diary on, and says what it did'); end if;
  r2 := public.agent_met_save(jsonb_build_object('client_key', k3, 'how', 'Event', 'who', 'Neighbour', 'name', 'Rb Una Sample'));
  if coalesce(((r2->>'already_saved')::boolean and r2->>'id' = m1::text and (r2 - 'already_saved') = (r - 'already_saved')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent twice it is one meeting, and says the same'); end if;
  r2 := public.agent_diary_get(m1);
  if coalesce((r2->>'channel' = 'event' and r2->>'words' = 'Rb School Fair · Rb likes the garden' and r2->'met' = '{"how":"Event","who":"Neighbour","sit":["Rb thinking of moving"]}' and not (r2->>'pre_diary')::boolean and jsonb_array_length(r2->'tags') = 2 and jsonb_array_length(r2->'files') = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it reads as an entry, with its chips'); end if;
  if coalesce((public.agent_diary_list('{"q":"thinking moving una"}')->'entries'->0->>'id' = m1::text and exists (select 1 from jsonb_array_elements(public.agent_diary_list('{"filter":"in_person","limit":100}')->'entries') z where z->>'id' = m1::text)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('found by a chip, and it is in person'); end if;
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k3, 'channel', 'note', 'words', 'Rb other words'));
  if coalesce(((r2->>'existing')::boolean and (r2->>'differs')::boolean and r2->>'id' = m1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note never lands on a meeting''s key'); end if;
  begin execute format('update public.crm_communications set summary = %L where id = %L', 'x', m1); bad := bad || E'\n' || upper('changing a meeting''s words') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing a meeting''s words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set met = %L where id = %L', '{}', m1); bad := bad || E'\n' || upper('changing a meeting''s chips') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing a meeting''s chips') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set met_said = %L where id = %L', '{}', m1); bad := bad || E'\n' || upper('changing what a meeting''s save said') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing what a meeting''s save said') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set met_tidied_at = now(), occurred_at = now() where id = %L', m1); bad := bad || E'\n' || upper('moving a meeting''s time while it is tidied') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('moving a meeting''s time while it is tidied') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set met_tidied_at = now() where id = %L', e6); bad := bad || E'\n' || upper('tidying an entry that is not a meeting') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tidying an entry that is not a meeting') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communications where id = %L', m1); bad := bad || E'\n' || upper('deleting a meeting') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleting a meeting') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce((public.agent_met_tidied(m1, true)->>'tidied_at' is not null and (public.agent_met_tidied(m1, false)->'tidied_at') = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Done on To tidy, and back'); end if;
  if coalesce((public.agent_met_add(m1, '{"sit":["Rb wants a call"]}')->>'id' = m1::text and public.agent_diary_get(m1)->'met'->'sit' = '["Rb thinking of moving"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a chip added at his desk goes on the person, never on the meeting'); end if;
  -- its tags put right: while who and where both stay, they stay on one row, which 101 reads to know what they said they owned
  tw := public.met_owned_at(x1, x2);
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2), jsonb_build_object('kind', 'person', 'id', du2)));
  if coalesce((jsonb_array_length(r2->'tags') = 3 and exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) and public.met_owned_at(x1, x2) = tw and (select count(*) from public.crm_communication_links where communication_id = m1) = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone added to a meeting: who and where stay together'); end if;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1)));
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2)));
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = m1) = 1 and exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) and public.met_owned_at(x1, x2) = tw), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home taken off a meeting and put back: who and where are together again'); end if;
  -- with a second person, or a second home, tagged as well: the two the meeting was saved with are the pair
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'person', 'id', du2)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2)));
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) = 1 and public.met_answer(m1)->>'contact_id' = x1::text and public.met_owned_at(x1, x2) = tw), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home put back on a meeting with a couple: it is with the one he met'); end if;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', h3)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'property', 'id', x2)));
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) = 1 and jsonb_array_length(public.agent_diary_get(m1)->'tags') = 3 and public.met_answer(m1)->>'property_id' = x2::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another home tried, then the first put back beside it: the first is the pair, and both are tagged'); end if;
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3)));
  if coalesce(((select count(*) from public.crm_communication_links where communication_id = m1) = 1 and public.met_answer(m1)->>'contact_id' = du2::text and public.met_answer(m1)->>'property_id' = h3::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put onto somebody else: To tidy names them, and where'); end if;
  if coalesce((jsonb_array_length(r2->'tags') = 2 and r2->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3)) and not exists (select 1 from public.crm_communication_links where communication_id = m1 and (contact_id = x1 or property_id = x2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and put onto somebody else, nothing of the first is left'); end if;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rb Vi Sample","place":"Rvhill"}'); du := (r->>'contact_id')::uuid;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du)));
  if coalesce((public.met_answer(m1)->>'contact_id' = du2::text and public.met_answer(m1)->>'property_id' = h3::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('somebody added after a meeting was put right: it stays with the ones it was put right to'); end if;
  if coalesce((public.agent_diary_get((r->>'id')::uuid)->'met'->>'place' = 'Rvhill' and public.agent_diary_list('{"q":"rvhill"}')->'entries'->0->>'id' = r->>'id'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone met with only a suburb: the entry says it, and is found by it'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb it was her sister', 'corrects', r->>'id'));
  if coalesce((r->>'channel' = 'note' and r->>'direction' = 'internal'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction is a note, never a second call'); end if;
  -- a might sell: its lead too, and "Same person" moves the meeting with them
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rb Una Sample","phone":"021 555 0142","address":"72 Rb Diary Road"}');
  m1 := (r->>'id')::uuid; du := (r->>'contact_id')::uuid; j1 := (r->>'lead_id')::uuid; h1 := (r->>'property_id')::uuid;
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3)));
  if coalesce((jsonb_array_length(r2->'tags') = 4 and public.met_answer(m1)->>'lead_id' = j1::text and public.met_answer(m1)->>'property_id' = h1::text and public.met_answer(m1)->>'contact_id' = du::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a place added to a meeting that made a lead: it still answers with its lead'); end if;
  r := public.met_answer(m1);
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'lead', 'id', j1)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1)));
  if coalesce((public.met_answer(m1) = r and (select count(*) from public.crm_communication_links where communication_id = m1) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the home taken off a meeting with a lead and put back: as it was'); end if;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'lead', 'id', j1)));
  if coalesce((public.met_answer(m1) = r and (select count(*) from public.crm_communication_links where communication_id = m1) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and its lead taken off and put back: as it was'); end if;
  perform public.agent_diary_tags(m1, '[]'::jsonb); perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1))); perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'person', 'id', du2)));
  if coalesce((public.met_answer(m1) = r and jsonb_array_length(public.agent_diary_get(m1)->'tags') = 5), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('all taken off, then put back bit by bit with others: the first three are together again'); end if;
  -- the lead moved to another home since: its home there is the meeting's, even with the first one tagged beside it
  update public.leads set property_id = h3 where id = j1;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du)));
  if coalesce((public.met_answer(m1)->>'property_id' = h3::text and public.met_answer(m1)->>'lead_id' = j1::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its lead moved to another home: that home is the pair'); end if;
  update public.leads set property_id = h1 where id = j1; perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'person', 'id', du)));
  if du <> x1 then
    select l.id into l3 from public.person_links l where l.contact_id = du and l.doubt_contact_id = x1 and l.doubt is not null limit 1;
    if l3 is null then update public.person_links set doubt = 'Rb same?', doubt_contact_id = x1, matched_by = 'new' where source = 'lead' and source_id = j1 returning id into l3; end if;
    perform public.agent_person_link_resolve(l3, true);
    if coalesce((exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1) and not exists (select 1 from public.crm_communication_links where contact_id = du) and public.agent_diary_get(m1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('"Same person" takes the meeting to the one kept'); end if;
  else if coalesce((false), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the two meetings should have been two people'); end if; end if;

  -- 12. a person, lead or place is removed: every entry stays, and says so
  select count(*) into n from public.crm_communications;
  update public.leads set contact_id = null where contact_id = ned; delete from public.person_links where contact_id = ned;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step for Ned', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)), 'step', jsonb_build_object('title', 'Rb ring Ned', 'due_on', nz + 3))); e5 := (r->>'id')::uuid;
  n := n + 1;
  delete from public.crm_contacts where id = ned;
  if coalesce((public.agent_diary_get(e5)->'step'->>'title' = 'Rb ring Ned' and public.agent_diary_get(e5)->'step'->'id' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a next step he wrote stays on the entry when the person goes'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb correcting it', 'corrects', e5)); n := n + 1;
  if coalesce((r->'tags'->0->>'label' = 'Rb Ned Sample' and (r->'tags'->0->>'removed')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction about someone removed still names them'); end if;
  delete from public.leads where id = l2;
  delete from public.leads where id = l1;
  delete from public.properties where id = p2;
  delete from public.properties where id = p1;
  if coalesce(((select count(*) from public.crm_communications) = n), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not one entry went'); end if;
  r := public.agent_diary_get(e3);
  if coalesce((r->>'words' = 'Rb old way' and (select count(*) from jsonb_array_elements(r->'tags') z where (z->>'removed')::boolean) = 3 and r->'tags' @> '[{"kind":"person","label":"Rb Ned Sample","removed":true},{"kind":"property","label":"14 Rb Diary Road","removed":true}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its tags keep the names and say removed'); end if;
  r := public.agent_diary_get(e1);
  if coalesce((r->>'words' = w2 and (select count(*) from jsonb_array_elements(r->'tags') z where (z->>'removed')::boolean) = 4 and r->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary, 'removed', false))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the others on it stay'); end if;
  if coalesce((jsonb_array_length(public.agent_diary_list('{"q":"ned sample old"}')->'entries') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('still found by the name'); end if;
  r := public.agent_diary_tags(e3, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary)));
  if coalesce((jsonb_array_length(r->'tags') = 4), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('fixing the tags keeps what was removed'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb late from the phone', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned, 'label', 'Rb Ned Sample'))));
  if coalesce((r->'tags'->0->>'label' = 'Rb Ned Sample' and (r->'tags'->0->>'removed')::boolean and r->>'words' = 'Rb late from the phone'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note written with no signal about someone since removed is not lost'); end if;

  if coalesce((sig0 = (select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) from public.signatures)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signatures untouched'); end if;
  raise exception 'ROLLBACK % checks passed%', n_ok, case when bad = '' then ', none failed' else E'\nFAILED:' || bad end;
end $t$;
