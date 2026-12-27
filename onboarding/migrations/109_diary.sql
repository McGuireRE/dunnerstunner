-- 109 (provisional until go-live): the Diary, passes 1 and 2 (onboarding/DIARY-PLAN.md). Tim, 25 December 2026, 7:58am:
-- "Yes to 1 2 3 4 6. No to 5." Written and tested on the local stand-in only (tests/diary-rollback.js, tests/diary-race.js). NOT applied.
--
-- A diary entry IS a touch: a row in crm_communications, with its tags in crm_communication_links. No second table of interactions.
--   crm_communications       five new columns. His original words are `summary`, as every touch's already are. From now on no row is ever
--                            changed or deleted, by anyone: the words, when it happened (occurred_at) and when it was recorded (created_at).
--                            A correction is a new entry pointing at the first (corrects).
--   crm_communication_links  the tags. They can be fixed (the words can't), each fix kept in diary_tag_changes. New: an offer can be tagged,
--                            a lead can be tagged by itself, and removing a person, property, lead or offer no longer takes the tag with it:
--                            the tag keeps the name and says the file was removed (Tim's answer 4).
--   diary_tag_changes, diary_answers, diary_accounts, diary_personal: new (Records map rows added first). Tim reads them; only the functions
--                            below write; rows never change, except that an account is approved once.
-- Tim, and the service role, could write both touch tables directly until now. Nothing did (the portal logs a touch with agent_lead_touch), so
-- that is closed: only the functions below write any of the six.
-- No stored row changes. Eight functions are replaced from their LIVE definitions (their fingerprints are checked first, and the migration
-- stops if another job has changed one): agent_lead_touch now files a diary entry and answers as before; agent_lead_use_record moves every
-- entry about the old place when nobody else is there, not only the lead's; lead_person_join (097) moves the person on every entry about that lead; agent_area_report_sent (086)
-- files "Not sent after all." as a correction instead of deleting the touch; agent_goal_double_join (097) joins two leads that one entry names;
-- double_plan (108's) says beforehand what happens to a diary step; and the "last in touch" on a lead's tile (lead_tile_json, 101's) and on the map
-- (agent_pipeline, 107's) leaves out a correction, and a report he said was not sent after all.
-- A meeting saved with Contact chips (101) is an entry too, with the chips as he tapped them. Its row is locked like the rest, but for the two things
-- 101 keeps beside it: what the save told him, written once, and when he tidied it. The phone's own key is 101's column, shared.
-- Two homes joined (097) need no change there: it sets properties.replaced_by, and a trigger here moves their tags. Changed lines say 109.
-- Never shared: nothing here is reachable by a vendor, a buyer or a signed-out visitor, and no function sends anything.
-- agent_lead_touch differs in two ways for a page opened before this: a "note" or "other" with no words, and a time ahead of now, are refused.
-- Reviews of 25 December 2026: fixes marked (R1) and (R2).
-- Locks (portal-db-locking): the rows an entry touches are taken together without waiting, and tried again (diary_take).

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

-- ── 1. The entry ──────────────────────────────────────────────────────────────────────────────────
-- true for the touches logged before the diary (the default at the moment the column is made), false for everything after
alter table public.crm_communications add column pre_diary boolean not null default true;
alter table public.crm_communications alter column pre_diary set default false;
alter table public.crm_communications
  add column day_only boolean not null default false,          -- he gave the day and no time: never shown with one
  add column phone_at timestamptz,                             -- written with no signal: when the phone says he saved it (created_at is when it reached here)
  add column corrects uuid references public.crm_communications(id),
  add column step jsonb check (jsonb_typeof(step) = 'object'),  -- (R1) {title, due_on}: the next step as he wrote it. The reminder is a crm_tasks row, which can change or go
  add column sent_print text,                                  -- (R2) the fingerprint of what the phone sent, to tell a resend from a change
  add column clock_off int;                                    -- (R1) seconds the phone's clock was out when it sent this (minus: fast); null when it was right
-- (R2) a lead's place swapped for the record already kept ("use that record"): a note still on a phone about the old one follows it
alter table public.properties add column replaced_by uuid references public.properties(id) on delete set null;
create index properties_replaced_by on public.properties (replaced_by) where replaced_by is not null;
create index crm_comm_corrects on public.crm_communications (corrects) where corrects is not null;
comment on column public.crm_communications.summary is '109: his original words, exactly as he wrote or spoke them. Never changed.';
-- Beside a meeting (101) stand what its save told him, written once, and when he tidied it: neither is part of what happened. All else stays
create function public.guard_diary_entry() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.met is not null and (old.met_said is null or new.met_said is not distinct from old.met_said)
     and (to_jsonb(new) - 'met_said' - 'met_tidied_at') = (to_jsonb(old) - 'met_said' - 'met_tidied_at') then return new; end if;
  raise exception 'Records in % cannot be changed or deleted', tg_table_name;
end $$;
create trigger crm_communications_immutable before update or delete on public.crm_communications for each row execute function public.guard_diary_entry();
-- (R1) recorded means when it reached here, whoever writes it
create function public.diary_recorded() returns trigger language plpgsql set search_path = public as $$
begin new.created_at := now(); new.pre_diary := false; return new; end $$;
create trigger crm_communications_recorded before insert on public.crm_communications for each row execute function public.diary_recorded();
create trigger crm_communications_no_truncate before truncate on public.crm_communications for each statement execute function public.no_change();

-- ── 2. The tags ───────────────────────────────────────────────────────────────────────────────────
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

-- a record is about to be deleted: its tags keep its name. (The four foreign keys above then find nothing left to empty.)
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

-- A home that another took over (097's join, or a lead's "use that record"): every tag on it goes to the one kept, once. 097 moves what it
-- can by itself, but leaves an entry about both homes tagged with the one that went, because an entry can hold two tags its test takes for one.
create function public.diary_home_replaced() returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.crm_communication_links x where x.property_id = new.id and x.gone = '{}'::jsonb and exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = new.replaced_by
     and y.contact_id is not distinct from x.contact_id and y.lead_id is not distinct from x.lead_id and y.offer_id is not distinct from x.offer_id and y.role = x.role and y.gone = '{}'::jsonb);
  update public.crm_communication_links set property_id = new.replaced_by where property_id = new.id;
  return null;
end $$;
create trigger properties_diary_replaced after update of replaced_by on public.properties for each row when (new.replaced_by is not null and new.replaced_by is distinct from old.replaced_by) execute function public.diary_home_replaced();

-- Tim reads both tables; only functions write them
drop policy crm_communications_agent on public.crm_communications;
drop policy crm_communication_links_agent on public.crm_communication_links;
create policy crm_communications_agent_read on public.crm_communications for select to authenticated using (public.is_agent());
create policy crm_communication_links_agent_read on public.crm_communication_links for select to authenticated using (public.is_agent());
revoke all on public.crm_communications, public.crm_communication_links from anon, authenticated, service_role;   -- (R1) the service role too
grant select on public.crm_communications, public.crm_communication_links to authenticated, service_role;

-- ── 3. What sits beside an entry ──────────────────────────────────────────────────────────────────
create table public.diary_tag_changes (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  at timestamptz not null default clock_timestamp(),
  by text not null check (length(by) <= 254),
  before jsonb not null check (jsonb_typeof(before) = 'array'),   -- [{kind, id, label}]
  after jsonb not null check (jsonb_typeof(after) = 'array')
);
-- the guiding questions he was asked, and his answer in his own words, or that he skipped it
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
-- every version of the tidied account, the AI's and his own; only an approved one counts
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
-- personal matters, kept apart: never in the account, never read by the AI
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

-- ── 4. Helpers (internal) ─────────────────────────────────────────────────────────────────────────
-- his words exactly: only line endings made alike, and characters no keyboard types taken out. Too long is refused, never cut.
create function public.diary_words(p_text text, n int) returns text language plpgsql immutable set search_path = public as $$
declare v text := regexp_replace(replace(replace(coalesce(p_text, ''), E'\r\n', E'\n'), E'\r', E'\n'), '[\x01-\x08\x0b\x0c\x0e-\x1f\x7f]', '', 'g');
begin
  if btrim(v, E' \n\t') = '' then return ''; end if;
  if length(v) > n then raise exception 'That is too long (% characters at most)', n; end if;
  return v;
end $$;
-- what was sent, less what differs between two sends of the same thing: the phone's clock, and the names beside the tags
create function public.diary_print(p jsonb) returns text language sql immutable set search_path = public as $$
  select md5(((p - 'sent_at' - 'phone_at' - 'tags' - case when p->>'at_clock' = 'true' then 'at' else '' end) || jsonb_build_object('tags',
    case when jsonb_typeof(p->'tags') = 'array' then (select coalesce(jsonb_agg(jsonb_build_object('kind', x->'kind', 'id', x->'id') order by x->>'kind', x->>'id'), '[]'::jsonb) from jsonb_array_elements(p->'tags') x) end))::text)
$$;
create function public.diary_uuid(p text) returns uuid language plpgsql immutable set search_path = public as $$
begin return p::uuid; exception when others then return null; end $$;

-- the tags on an entry, one each: [{kind, id, label, removed}]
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
    -- (R1) two removed people of one name are two people; a place or lead can be on several rows
    select 5, 'person', null::uuid, k.gone->>'person', true from k where k.gone ? 'person'
    union all
    select distinct 5, g.key, null::uuid, g.value, true from k, jsonb_each_text(k.gone) g where g.key <> 'person')
  select coalesce(jsonb_agg(jsonb_build_object('kind', t.kind, 'id', t.id, 'label', t.label, 'removed', t.removed) order by t.o, t.label, t.id), '[]'::jsonb) from t
$$;

-- the fingerprint of everything an account is written from
create function public.diary_basis(p_entry uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce((select summary from public.crm_communications where id = p_entry), '')
    || '|' || coalesce((select string_agg(a.id::text, ',' order by a.id) from public.diary_answers a where a.answer <> ''
         and (a.communication_id = p_entry or a.communication_id in (select c.id from public.crm_communications c where c.corrects = p_entry))), '')   -- (R1) an answer on a correction counts
    || '|' || coalesce((select string_agg(c.id::text, ',' order by c.id) from public.crm_communications c where c.corrects = p_entry), ''))
$$;

-- one entry for the screen. p_full: with its answers, every version, personal notes and tag fixes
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
    -- (R1) the step as he wrote it; the reminder beside it may since have been ticked off, changed on its lead, or gone with a removed person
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

-- the home a place's notes belong to now: the one that took over, when the place itself is out of use (joined, or left with no address).
-- One still in use is itself.
create function public.diary_home_kept(p_id uuid) returns uuid language plpgsql stable security definer set search_path = public as $$
declare i uuid := p_id; nx uuid;
begin
  for n in 1 .. 8 loop
    select replaced_by into nx from public.properties where id = i and (btrim(coalesce(address, '')) = '' or public.property_is_removed(id));
    exit when nx is null; i := nx;
  end loop;
  return i;
end $$;

-- the tags asked for, checked: [{kind, id, label}] in, the same with each person, home and lead followed to the one it was joined to. A record that
-- is no longer there comes back with id null and the name the phone had, so a note written with no signal is never lost with it.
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

-- writes tags (from diary_tags_clean). A lead's tag carries its property when that is tagged too, as agent_lead_touch's does, so
-- "use that record" moves both; an offer's likewise.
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

-- of the tags of one kind: the only one, or else the one that was there at first (p_org)
create function public.diary_tag_one(p_tags jsonb, p_org jsonb, p_kind text) returns uuid language sql immutable security definer set search_path = public as $$
  select (x->>'id')::uuid from jsonb_array_elements(p_tags) x where x->>'kind' = p_kind
    and ((select count(*) from jsonb_array_elements(p_tags) y where y->>'kind' = p_kind) = 1 or p_org @> jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', x->>'id'))) limit 1
$$;

-- takes the records an entry is about, all together and without waiting, 8 tries (about 2.4 s), then "Busy, try again" with nothing kept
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

-- ── 5. Tim's functions ────────────────────────────────────────────────────────────────────────────
-- Saves and locks an entry. p: client_key, channel, direction, at (a time, with its offset) or on (YYYY-MM-DD, a day with no time), at_clock (true
-- when `at` came from the phone's clock, not typed), phone_at (when the phone saved it), sent_at (the phone's clock now), words, source, corrects,
-- tags [{kind, id, label}], files [the keys its photos are filed under], step {title, due_on}. The same client_key again answers the entry
-- already kept, with differs: true when what was sent isn't what is kept (R1): the phone then keeps the new words, to save as an entry of their own. A correction with no tags takes the first entry's.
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
  -- (R1) how far out the phone's clock is, from what it says the time is now. Two minutes either way is only the trip here.
  if coalesce(p->>'sent_at', '') ~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then
    begin off := round(extract(epoch from now() - (p->>'sent_at')::timestamptz)); exception when others then off := null; end;
    if abs(off) <= 120 then off := null; end if;
  end if;
  if coalesce(p->>'phone_at', '') ~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then
    begin ph := (p->>'phone_at')::timestamptz + make_interval(secs => coalesce(off, 0)); exception when others then ph := null; end;
    if ph > now() then ph := now(); end if;
    if ph < timestamptz '2020-01-01' then ph := null; end if;
  end if;
  -- when it happened: a time, or a day with no time, never a guess. A date is read one way only, and a time must say its offset (R1)
  if coalesce(p->>'on', '') <> '' then
    if p->>'on' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;
    begin d := (p->>'on')::date; exception when others then raise exception 'Check the date'; end;
    if d > nz then raise exception 'That date is in the future'; end if;
    dayonly := true; at := least((d + time '12:00') at time zone 'Pacific/Auckland', now());
  elsif coalesce(p->>'at', '') <> '' then
    if p->>'at' !~ '^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$' then raise exception 'Check the date'; end if;
    begin at := (p->>'at')::timestamptz; exception when others then raise exception 'Check the date'; end;
    if (p->>'at_clock') = 'true' then at := at + make_interval(secs => coalesce(off, 0)); end if;
    -- (R2) a time he typed is kept or refused, never moved; one from the phone's clock can be a little fast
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
    -- a lead has one next step at a time. One already waiting is never written over: this one is kept beside the entry instead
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

-- The list, newest happening first. p: q (every word must be there), filter ('calls', 'in_person', 'to_approve'), person, property, lead,
-- before {at, id} (the last one shown), limit. A person's list has entries tagged to them; a property's also those of its leads and offers.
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

-- Puts the tags right. p_tags is the whole new list. The words and times never change, and what the tags were is kept.
-- A tag whose record was removed stays: it is part of the history.
create function public.agent_diary_tags(p_id uuid, p_tags jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare was jsonb; tags jsonb; had jsonb; org jsonb; cur jsonb; pe uuid; ho uuid; le uuid; made timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if p_tags is null or jsonb_typeof(p_tags) <> 'array' then raise exception 'Nothing to save'; end if;   -- (R1) an empty list takes them all off; nothing at all doesn't
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || p_id));
  -- the records and then this entry's own tags, never waited for: a join may hold the tags and want one of the records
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
  -- the pair a meeting has now, before its rows are made again
  cur := public.diary_tags_clean((select jsonb_agg(jsonb_build_object('kind', k.key, 'id', k.value)) from jsonb_each_text((select jsonb_strip_nulls(jsonb_build_object('person', x.contact_id, 'property', x.property_id, 'lead', x.lead_id)) from public.crm_communication_links x
    where x.communication_id = p_id and x.contact_id is not null and (x.property_id is not null or x.lead_id is not null) order by x.created_at, x.id limit 1)) k));
  update public.crm_communication_links set contact_id = null, property_id = null, lead_id = null, offer_id = null where communication_id = p_id and gone <> '{}'::jsonb;
  delete from public.crm_communication_links where communication_id = p_id and gone = '{}'::jsonb;
  perform public.diary_tags_put(p_id, tags);
  -- a meeting (101) says who was met, where, and which lead on one row, and 101 reads them together. Of each kind it is the only one tagged now, or
  -- else the one the meeting was saved with (its tags before they were first changed), so taking one off and putting it back changes nothing, or
  -- else the one it is paired with now. The lead it was saved with brings its own home first: that lead may have been moved since.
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

-- His answers to the guiding questions, in his own words. p_batch: the phone's key for this Save. p_items: [{question, answer}], '' = skipped.
create function public.agent_diary_answer(p_id uuid, p_batch uuid, p_items jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x jsonb; i int := 0; q text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.crm_communications where id = p_id) then raise exception 'Entry not found'; end if;
  if p_batch is null or jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 20 then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || (select coalesce(corrects, id) from public.crm_communications where id = p_id)));   -- (R2) an answer on a correction counts for the first entry's account
  if exists (select 1 from public.diary_answers where batch = p_batch) then
    if exists (select 1 from public.diary_answers where batch = p_batch and communication_id <> p_id) then raise exception 'Those answers are on another entry'; end if;
    -- (R1) the same Save again: says so when these aren't the answers kept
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

-- A personal note, kept apart from the account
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

-- His own version of the account. p_from: the version he had open (null if there was none); a newer one means he looks again first. p_basis: the
-- entry's fingerprint as he saw it (R1), so words that came in while he wrote leave it out of date rather than looking covered. The same text
-- again, once he has seen what was added, is a new version: his word that it still stands. What the AI's version had to check stays with it.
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
    -- (R2) only two kinds can be settled by an edit: a word or figure he took out, and something left out that he put in. The rest stay until he approves
    (select coalesce(jsonb_agg(f order by o), '[]'::jsonb) from jsonb_array_elements(coalesce(a.flags, '[]'::jsonb)) with ordinality z(f, o)
      where not (coalesce(f->>'kind', '') = 'word' and position(lower(f->>'find') in lower(w)) = 0) and not (coalesce(f->>'kind', '') = 'left' and position(lower(f->>'find') in lower(regexp_replace(w, '\s+', ' ', 'g'))) > 0)), p_basis);
  return public.diary_json(p_id, true);
end $$;

-- Approves the newest version, once. Refused when words were added after it was written.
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

-- Next steps from the diary that no lead is carrying, for Needs you; and ticking one off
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

-- ── 5b. The eight functions replaced (from their live definitions) ─────────────────────────────────────────────
-- (R1) A touch from the lead page is a diary entry in every way: locked, never dated ahead, sent twice kept once when it carries a client_key.
-- Asks and answers as before (the crm_communications row).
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
  -- the owner links this lead made go with it (a link a file ended stays ended)
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
  select o.contact_id, tg.id, 'owner', true, current_date, 'lead' from public.crm_property_links o
   where o.property_id = old.id and o.role = 'owner' and o.is_current and o.source = 'lead'
  on conflict (contact_id, property_id, role) do update set
    is_current = case when x.source = 'lead' then true else x.is_current end,
    ended_on = case when x.source = 'lead' then null else x.ended_on end;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and source = 'lead';
  -- 099: whoever was interested in the old place was interested in this one: one record for the place, the later date kept
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, notes, source)   -- 099
  select o.contact_id, tg.id, o.role, true, o.started_on, o.notes, o.source from public.crm_property_links o where o.property_id = old.id and o.is_current and o.role in ('enquirer', 'open_home_attendee', 'viewing')   -- 099
  on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null, started_on = greatest(x.started_on, excluded.started_on);   -- 099
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = old.id and is_current and role in ('enquirer', 'open_home_attendee', 'viewing');   -- 099
  update public.crm_tasks set property_id = tg.id where lead_id = l.id and property_id = old.id;
  k0 := public.sales_prop_key(old.address); k1 := public.sales_prop_key(tg.address);
  if k0 is not null and k1 is not null and k0 <> k1 then update public.property_notes set prop_key = k1, updated_at = now() where lead_id = l.id and prop_key = k0; end if;
  if old.address <> '' and not exists (select 1 from public.crm_property_links x where x.property_id = old.id and x.is_current) then update public.properties set address = '' where id = old.id; end if;
  -- 109: the diary. The place kept is itself from here on. Where the old one is let go (no address now), every entry about it goes with it, whichever
  -- lead or none it names (no other lead shares the place, checked above): the trigger properties_diary_replaced. Where somebody else is still
  -- there, it stays a place of its own, and only this lead's entries and their steps go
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

-- 086's "I've sent it" and "Not sent after all": the send still files its touch, and taking it back used to delete that touch. Nothing in the
-- diary is deleted, so now the entry stays with "Not sent after all." under it. The lead's mark and the last contact go back as before.
create or replace function public.agent_area_report_sent(p_id uuid, p_how text, p_on boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.area_reports; cid uuid; t uuid; at_ timestamptz; wasc timestamptz; tg jsonb; tg2 jsonb; hp uuid;   -- 109: tg, tg2, hp
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  -- one send or undo at a time for a person, before any row is held: an undo looks at all their other sends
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
        -- 109: the records the tags point at, not who they are kept as now: an entry can name both of two people since joined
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
      -- only while nothing has been logged since; never earlier than another send still standing (one to a record since joined to this one)
      update public.crm_contacts set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))
       where id = cid and last_contacted_at = r.sent_at;
      -- the others of theirs still sent: one that would put this send's time back gets the contact before this one instead, and one sent after
      -- that contact (to a record since joined, say) remembers it too, so it is never lost
      update public.area_reports y set sent_prev = case when y.sent_prev = r.sent_at then r.sent_prev else greatest(y.sent_prev, r.sent_prev) end
       where y.id <> r.id and y.sent_at is not null and (y.sent_prev = r.sent_at or y.sent_at > r.sent_prev) and public.person_kept(y.contact_id) = cid;
    end if;
  end if;
  if r.lead_id is not null and r.kind = 'seller' then perform public.area_report_mark(r.lead_id); end if;
  return public.area_report_state(r.id);
end $$;

-- from 097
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
    -- both are on this lead: the duplicate's row (and its person_links row, which may be the doubt being resolved) becomes the
    -- target's; the target's own second row goes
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
  -- this goal's own "what they want" belongs to the goal
  update public.crm_profiles set contact_id = p_target where lead_id = p_lead and contact_id = p_dup;
  -- an owner link the duplicate had from this lead's place goes to the target (never reviving a link a file ended)
  if l.property_id is not null and exists (select 1 from public.crm_property_links o where o.contact_id = p_dup and o.property_id = l.property_id and o.role = 'owner' and o.is_current and o.source = 'lead') then
    insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_target, l.property_id, 'owner', true, current_date, 'lead')
    on conflict (contact_id, property_id, role) do update set
      is_current = case when x.source = 'lead' then true else x.is_current end,
      ended_on = case when x.source = 'lead' then null else x.ended_on end;
    -- (F3) and the duplicate's own ends, unless another goal of theirs is at the same place
    if not exists (select 1 from public.lead_people x join public.leads o on o.id = x.lead_id where x.contact_id = p_dup and o.property_id = l.property_id) then
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_dup and property_id = l.property_id and role = 'owner' and source = 'lead';
    end if;
  end if;
  -- (F1) the same test the resolve uses to archive the duplicate: nothing left that names them
  gone := not exists (select 1 from public.person_links x where x.contact_id = p_dup) and not exists (select 1 from public.aml_files x where x.contact_id = p_dup);
  if not gone then return; end if;
  perform public.person_join_rest(p_lead, p_dup, p_target);   -- 097: the same lines, now a function of their own
end $function$;

-- 097's join of two goals, which stops on an entry that names both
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
  -- one open step to a goal (069's reminders count as one): the kept goal's stays, and the other's goes into the notes
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if t.source = 'diary' and t.communication_id is not null then update public.crm_tasks set lead_id = null where id = t.id;   -- 109: a diary entry's step stays beside its entry, in Needs you, as one written while the goal had a step does
      elsif coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  -- people not already on it, never as the one to connect with first (that is the person both goals are for)
  update public.lead_people x set lead_id = p_keep, connect_first = false where x.lead_id = p_go and not exists (select 1 from public.lead_people y where y.lead_id = p_keep and y.contact_id = x.contact_id);
  -- 109: an entry can name both goals, and then keeps one tag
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
  -- blanks on the kept goal are filled; what differs goes into its notes under a dated line
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if public.lead_source_read(k.source, k.came_from) <> public.lead_source_read(g.source, g.came_from) then o := o || ('source: ' || public.contact_how_word(public.lead_source_read(g.source, g.came_from))); end if;   -- 099: as each one reads, a sales report goal by its words
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  -- 099: a source it had none of is filled, and what tipped him off on either stays. A sales report goal with no source set is one by its words (came_from):
  -- where those come across (next, the kept one having none) they say so by themselves and nothing is set; where the kept one has words of its own they
  -- can't, so the source is set, or the goal would stop reading as the sales report on Leads (the report's own functions go by came_from, as they did)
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

-- what Tim is told before he joins two goals (097, last changed by 098), the one sentence that a diary step changes. The rest of that function is as it was: its
-- fingerprint is checked at the top
do $x$ declare d text := pg_get_functiondef('public.double_plan(text,uuid,uuid)'::regprocedure); a text := $a$s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text;$a$;
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'The next step sentence is not where it was'; end if;
  execute replace(d, a, $b$s := s || (case when exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null and y.source = 'diary' and y.communication_id is not null) then 'Both have a next step. The one you keep stays, and the other stays with its diary entry.' else 'Both have a next step. The one you keep stays, and the other goes in the notes.' end);   -- 109$b$ || E'\n     ');
end $x$;

-- "Last in touch" on a lead's tile and on the map: a correction is not a contact, and a report not sent after all never was one
do $x$ declare f text; d text; a text := 'm.channel not in (''note'', ''sighting'')';
begin
  foreach f in array array['public.lead_tile_json(uuid)', 'public.agent_pipeline(uuid)'] loop
    d := pg_get_functiondef(f::regprocedure);
    if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'The last in touch line of % is not where it was', f; end if;
    execute replace(d, a, a || ' and m.corrects is null and not exists (select 1 from public.crm_communications z where z.corrects = m.id and z.source = ''area_report'') /* 109 */');
  end loop;
end $x$;

-- ── 6. For the AI (the service role only, from the doc-prefill function, which checks it is Tim first) ────────────────
-- What it may read: his words, his answers and his corrections, how it was and when. Never the names on the tags, and never the personal notes.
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
-- Keeps the AI's version, not approved. Refused if he added words, or wrote his own version (p_version, R1), while it was writing.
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

-- ── 7. Who may call what ──────────────────────────────────────────────────────────────────────────
-- (R2) new functions are given to every role, the service role among them, unless taken back: take all back, then give each only what it needs
do $x$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname ~ '^(agent_)?diary_' or p.proname in ('guard_diary_account', 'guard_diary_entry')) loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f.sig);
    if f.proname ~ '^agent_diary_' then execute format('grant execute on function public.%s to authenticated', f.sig); end if;
    if f.proname in ('diary_ai_inputs', 'diary_account_save') then execute format('grant execute on function public.%s to service_role', f.sig); end if;
  end loop;
end $x$;
