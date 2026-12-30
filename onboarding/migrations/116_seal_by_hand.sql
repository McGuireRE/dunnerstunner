-- 116 (holding number): Diary entries stay open until Tim seals them. Tim, 2:31pm NZDT 28 December 2026: "immediately sealing diary notes
-- automatically is a problem. please remove the automatic sealing, and make sealing a manual feature at any stage. sealing should be offered once a
-- property is transacted." And 2:45pm, by card: "Yes, open them all", so the 10 entries already on live open too: nothing here seals an existing row.
-- And 9:16pm the same day: "I also want to be able to delete entries if they are not sealed. I accidentally tapped "call" earlier."
-- NOT applied. Tests: tests/seal-rollback.js, tests/seal-race.js. Undo: put the page back; the database can stay (116's
-- own functions are then simply not called, and entries stay open).
--
-- An entry is open when sealed_at is null. While it is open its words, how it happened and when can change (agent_diary_edit), and each wording it had
--   before is kept in diary_earlier: a row as each visit takes over from another, not each letter, because the page saves as he types; and a row for a
--   wording that an account saved by then was written on. Nothing else about it changes.
-- Sealing (agent_diary_seal) is only ever Tim's tap. A sealed entry is what every entry was under 109: never changed or deleted, by anyone. It is never
--   unsealed. A correction can still be added, and is open until he seals that too. The guard on the table holds all of this, whoever writes.
-- Entries already there: open, as no entry was ever sealed by his choice. No stored row is changed by this file.
-- Deleting (agent_diary_delete) is only for an open entry, and only Tim's tap. The entry leaves every list, page, count, search and account, and he can put
--   it back (agent_diary_put_back), so a slip costs nothing. How: its links to people, homes, leads and offers come off, and nearly everything that shows an
--   entry reaches it through those; they are kept in removed_kept to go back on. The few that read entries directly leave out one with removed_at set.
--   Its corrections go and come back with it. Its reminder goes too, if it is still to do and as he wrote it. "Last in touch" goes back to the contact before.
--   A sealed entry, one with a sealed correction, and a line the portal filed itself can't be deleted. While deleted, nothing can be added to it.
--   What a meeting saved with Contact chips (101) made (the person, their tags, home or lead) stays: only the entry goes.
-- What stays as 109 made it: no entry's row is ever dropped; answers, account versions, personal notes and tag fixes never change; the tags can be put right,
--   sealed or not; when it was recorded never changes. An approved account whose entry he changes says so, as it does when he adds to it.
-- A meeting saved with Contact chips (101): its words can change, but not how or when, which 101 reads ownership from. A line the portal filed itself (an
--   area report sent, 086) can be sealed but not reworded.
-- The offer: a property file that is sold (unconditional) or settled, with entries not sealed yet. "Not now" is a line in the property's own history
--   (property_events, 009) and holds until the file next changes stage, so it is asked once more at settlement.
-- New: 7 columns, 1 table, 6 functions Tim calls. Replaced from their live text, checked first: guard_diary_entry, diary_basis, diary_json, agent_diary_list,
--   agent_diary_account_approve, diary_ai_inputs. Changed lines say 116. search_rows (114, and 115 after it) has one condition put into it as it stands, and
--   agent_area_report_sent (109) one sum changed, the same way.

set local lock_timeout = '5s';
do $x$ begin
  if to_regprocedure('public.agent_diary_add(jsonb)') is null then raise exception 'The Diary (109) goes live before this one'; end if;
  if md5(pg_get_functiondef('public.guard_diary_entry()'::regprocedure)) <> 'fd7dc23e3962aa275e2e26eed90d6232'
     or md5(pg_get_functiondef('public.diary_basis(uuid)'::regprocedure)) <> 'ed497cdd3002bbd505b2c6bd9674eb5c'
     or md5(pg_get_functiondef('public.diary_json(uuid,boolean)'::regprocedure)) <> 'a1176dd17319245cc40778b463e095a9'
     or md5(pg_get_functiondef('public.agent_diary_list(jsonb)'::regprocedure)) <> 'e51908704d83a9fa822cf19f398bc504'
     or md5(pg_get_functiondef('public.agent_diary_account_approve(uuid)'::regprocedure)) <> '9f93b8ce4d602e8d3f51a1d7cf16e9bb'
     or md5(pg_get_functiondef('public.diary_ai_inputs(uuid)'::regprocedure)) <> '7dcd99a9c426eb267ff0b2089097dda8' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

-- ── 1. Open, edited, sealed ───────────────────────────────────────────────────────────────────────
alter table public.crm_communications
  add column sealed_at timestamptz,        -- null: open
  add column sealed_by text check (length(sealed_by) <= 254),
  add column edited_at timestamptz,        -- when it last changed; null: as first saved
  add column edited_visit uuid,            -- the visit that changed it last: its earlier wording is in diary_earlier
  add column removed_at timestamptz,       -- when he deleted it; null: not deleted
  add column removed_by text check (length(removed_by) <= 254),
  add column removed_kept jsonb;           -- what came off it, to go back on: {links, names, tags, step}
alter table public.crm_communications add constraint crm_communications_sealed_check check ((sealed_at is null) = (sealed_by is null));
alter table public.crm_communications add constraint crm_communications_removed_check
  check ((removed_at is null) = (removed_by is null) and (removed_at is null) = (removed_kept is null) and (removed_at is null or sealed_at is null));
create index crm_communications_open on public.crm_communications (occurred_at desc) where sealed_at is null;
comment on column public.crm_communications.summary is '109, 116: his words, exactly as he wrote or spoke them. They can change until he seals the entry; what they were before is in diary_earlier.';

-- how an entry stood before a visit in which he changed it
create table public.diary_earlier (
  id uuid primary key default gen_random_uuid(),
  communication_id uuid not null references public.crm_communications(id),
  visit uuid not null,                     -- the page's key for one visit: a visit can have several rows, when two devices take turns or an account was written part way through it
  at timestamptz not null default clock_timestamp(),   -- when it stopped being the wording
  by text not null check (length(by) <= 254),
  words text not null,
  channel text not null,
  direction text,
  occurred_at timestamptz not null,
  day_only boolean not null
);
create index diary_earlier_entry on public.diary_earlier (communication_id, at desc);
alter table public.diary_earlier enable row level security;
create policy diary_earlier_agent_read on public.diary_earlier for select to authenticated using (public.is_agent());
revoke all on public.diary_earlier from public, anon, authenticated, service_role;
grant select on public.diary_earlier to authenticated, service_role;
create trigger diary_earlier_immutable before update or delete on public.diary_earlier for each row execute function public.no_change();
create trigger diary_earlier_no_truncate before truncate on public.diary_earlier for each statement execute function public.no_change();

-- What may happen to a kept row: 101's two notes beside a meeting (as before); sealing it, once; while it is open, a change to the words, how or
-- when whose earlier wording is already kept; and, never sealed, being deleted or put back with nothing else about it changed. All else is refused
create or replace function public.guard_diary_entry() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.met is not null and (old.met_said is null or new.met_said is not distinct from old.met_said)
     and (to_jsonb(new) - 'met_said' - 'met_tidied_at') = (to_jsonb(old) - 'met_said' - 'met_tidied_at') then return new; end if;
  if tg_op = 'UPDATE' and old.sealed_at is null and new.sealed_at is null and (old.removed_at is null) <> (new.removed_at is null) and old.source is distinct from 'area_report'   -- 116
     and (to_jsonb(new) - 'removed_at' - 'removed_by' - 'removed_kept') = (to_jsonb(old) - 'removed_at' - 'removed_by' - 'removed_kept') then return new; end if;
  if tg_op = 'UPDATE' and old.sealed_at is null and old.removed_at is null then   -- 116
    if new.sealed_at is not null and (to_jsonb(new) - 'sealed_at' - 'sealed_by') = (to_jsonb(old) - 'sealed_at' - 'sealed_by') then return new; end if;
    if new.sealed_at is null and new.edited_at is not null
       and (to_jsonb(new) - '{summary,channel,direction,occurred_at,day_only,edited_at,edited_visit}'::text[]) = (to_jsonb(old) - '{summary,channel,direction,occurred_at,day_only,edited_at,edited_visit}'::text[])
       and (old.edited_visit = new.edited_visit   -- the same visit, still typing
         or exists (select 1 from public.diary_earlier x where x.communication_id = old.id and x.visit = new.edited_visit   -- or how it stood just now is kept, to the letter
           and (x.words, x.channel, x.direction, x.occurred_at, x.day_only) is not distinct from (coalesce(old.summary, ''), old.channel, old.direction, old.occurred_at, old.day_only))) then return new; end if;
  end if;
  raise exception 'Records in % cannot be changed or deleted', tg_table_name;
end $$;

-- nothing is added to a deleted entry (from a page left open, or another device), whoever writes: not a tag, an answer, an account, a note or a correction
create function public.diary_not_removed() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.crm_communications m where m.removed_at is not null
      and m.id = (to_jsonb(new)->>(case tg_table_name when 'crm_communications' then 'corrects' else 'communication_id' end))::uuid) then
    raise exception 'This entry has been deleted. Put it back first'; end if;
  return new;
end $$;
do $x$ declare t text; begin
  foreach t in array array['crm_communications', 'crm_communication_links', 'diary_answers', 'diary_accounts', 'diary_personal', 'diary_tag_changes', 'diary_earlier'] loop
    execute format('create trigger %I before insert on public.%I for each row execute function public.diary_not_removed()', t || '_not_removed', t);
  end loop;
end $x$;

-- ── 2. What the screens read ──────────────────────────────────────────────────────────────────────
-- the corrections under an entry: not one he has deleted; under an entry that is itself deleted, those that went with it
create function public.diary_under(p_entry uuid) returns setof public.crm_communications language sql stable security definer set search_path = public as $$
  select c.* from public.crm_communications c join public.crm_communications m on m.id = c.corrects where c.corrects = p_entry and c.removed_at is not distinct from m.removed_at
$$;
-- the fingerprint of what he sees when he seals or deletes: the entry as it stands and every correction under it. If it has moved on since, it isn't sealed
create function public.diary_seen(p_entry uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce((select jsonb_build_array(m.summary, m.channel, m.direction, extract(epoch from m.occurred_at), m.day_only)::text from public.crm_communications m where m.id = p_entry), '')
    || '|' || coalesce((select string_agg(c.id::text || md5(coalesce(c.summary, '')), ',' order by c.id) from public.diary_under(p_entry) c), ''))
$$;
-- 109's, and how it happened, when, and a correction's words, wherever they are not as first saved. (Its own words were always in it.) So an entry never
-- changed, or changed and put back, gives 109's own print, and an account written or approved on it stands.
create or replace function public.diary_basis(p_entry uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce((select summary from public.crm_communications where id = p_entry), '')
    || '|' || coalesce((select string_agg(a.id::text, ',' order by a.id) from public.diary_answers a where a.answer <> ''
         and (a.communication_id = p_entry or a.communication_id in (select c.id from public.diary_under(p_entry) c))), '')   -- (R1) an answer on a correction counts. 116: diary_under
    || '|' || coalesce((select string_agg(c.id::text, ',' order by c.id) from public.diary_under(p_entry) c), '')
    || coalesce((select '|' || jsonb_build_array(m.channel, m.direction, extract(epoch from m.occurred_at), m.day_only)::text from public.crm_communications m
         cross join lateral (select e.* from public.diary_earlier e where e.communication_id = m.id order by e.at, e.id limit 1) f
         where m.id = p_entry and (m.channel, m.direction, m.occurred_at, m.day_only) is distinct from (f.channel, f.direction, f.occurred_at, f.day_only)), '')   -- 116
    || coalesce((select '|' || string_agg(c.id::text || md5(coalesce(c.summary, '')), ',' order by c.id) from public.diary_under(p_entry) c
         cross join lateral (select e.words from public.diary_earlier e where e.communication_id = c.id order by e.at, e.id limit 1) f
         where coalesce(c.summary, '') <> f.words), ''))   -- 116
$$;

-- 109's, and whether it is open, when it was sealed or last changed, and (in full) its earlier wordings
create or replace function public.diary_json(p_entry uuid, p_full boolean) returns jsonb language plpgsql stable security definer set search_path = public as $$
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
    'tags', case when m.removed_at is null then public.diary_tags_json(m.id) else m.removed_kept->'tags' end,   -- 116
    'corrections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'words', coalesce(c.summary, ''), 'recorded_at', c.created_at, 'sealed_at', c.sealed_at, 'edited_at', c.edited_at, 'editable', c.sealed_at is null and c.removed_at is null and c.source is distinct from 'area_report', 'seen', public.diary_seen(c.id)) order by c.created_at, c.id), '[]'::jsonb) from public.diary_under(m.id) c),
    'files', (select coalesce(jsonb_agg(jsonb_build_object('key', f.k, 'id', d.id, 'kind', d.kind, 'name', d.name, 'path', d.path, 'thumb_path', d.thumb_path, 'mime_type', d.mime_type, 'removed', d.archived_at is not null) order by f.o), '[]'::jsonb)
        from jsonb_array_elements_text(case when m.pre_diary or m.client_key is null then '[]'::jsonb else m.attachments end) with ordinality f(k, o) left join public.property_documents d on d.client_key = public.diary_uuid(f.k)),
    -- (R1) the step as he wrote it; the reminder beside it may since have been ticked off, changed on its lead, or gone with a removed person
    'step', case when m.step is not null then m.step || coalesce((select jsonb_build_object('id', t.id, 'done_at', case when t.title = m.step->>'title' and (t.due_at at time zone 'Pacific/Auckland')::date = (m.step->>'due_on')::date then t.done_at end,   -- (R2) another step done isn't this one done
        'changed', t.title <> m.step->>'title' or (t.due_at at time zone 'Pacific/Auckland')::date <> (m.step->>'due_on')::date) from public.crm_tasks t where t.communication_id = m.id order by t.created_at limit 1),
        jsonb_build_object('id', null, 'done_at', null, 'changed', true)) end,
    'sealed_at', m.sealed_at, 'edited_at', m.edited_at, 'editable', m.sealed_at is null and m.removed_at is null and m.source is distinct from 'area_report',   -- 116
    'deleted_at', m.removed_at, 'deletable', m.sealed_at is null and m.removed_at is null and m.source is distinct from 'area_report' and not exists (select 1 from public.diary_under(m.id) c where c.sealed_at is not null),   -- 116
    -- the homes it is about, by its own tags, its leads' and its offers': so one that is also about another home is never sealed with this one by default
    'homes', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'address', coalesce(nullif(btrim(h.address), ''), 'Another home')) order by h.address, h.id), '[]'::jsonb) from public.properties h where h.id in (
        select unnest(array[x.property_id, l.property_id, f.property_id]) from public.crm_communication_links x left join public.leads l on l.id = x.lead_id left join public.property_offers f on f.id = x.offer_id where x.communication_id = m.id)),
    'to_seal', m.removed_at is null and (m.sealed_at is null or exists (select 1 from public.diary_under(m.id) c where c.sealed_at is null)), 'seen', public.diary_seen(m.id),   -- 116
    'clock_off', m.clock_off, 'to_approve', a.id is not null and a.approved_at is null, 'approved_at', ap.approved_at,
    'approved_stale', ap.id is not null and ap.basis <> public.diary_basis(m.id));   -- (R1) approved, and words were added since
  if not p_full then return o; end if;
  b := public.diary_basis(m.id);
  return o || jsonb_build_object('basis', b,
    'earlier', (select coalesce(jsonb_agg(jsonb_build_object('until', x.at, 'words', x.words, 'channel', x.channel, 'direction', x.direction, 'happened_at', x.occurred_at, 'day_only', x.day_only) order by x.at desc, x.id), '[]'::jsonb) from public.diary_earlier x where x.communication_id = m.id),   -- 116
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('question', x.question, 'answer', x.answer, 'at', x.at) order by x.at, x.batch, x.n), '[]'::jsonb) from public.diary_answers x where x.communication_id = m.id),
    'versions', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'version', x.version, 'made_by', x.made_by, 'body', x.body, 'gaps', x.gaps, 'flags', x.flags, 'made_at', x.made_at,
        'approved_at', x.approved_at, 'stale', x.basis <> b) order by x.version desc), '[]'::jsonb) from public.diary_accounts x where x.communication_id = m.id),
    'personal', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'at', x.at) order by x.at, x.id), '[]'::jsonb) from public.diary_personal x where x.communication_id = m.id),
    'tag_changes', (select coalesce(jsonb_agg(jsonb_build_object('at', x.at, 'before', x.before, 'after', x.after) order by x.at), '[]'::jsonb) from public.diary_tag_changes x where x.communication_id = m.id));
end $$;

-- 109's list, with two filters more: 'open', the entries not sealed yet, and 'deleted', the only one that shows those
create or replace function public.agent_diary_list(p jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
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
       and case when f = 'deleted' then m.removed_at is not null and not exists (select 1 from public.crm_communications c where c.id = m.corrects and c.removed_at is not null) else m.removed_at is null end   -- 116
       and (f <> 'calls' or m.channel = 'call') and (f <> 'in_person' or m.channel in ('meeting', 'open_home', 'door_knock', 'event'))
       and (f <> 'to_approve' or (select a.approved_at is null from public.diary_accounts a where a.communication_id = m.id order by a.version desc limit 1))
       and (f <> 'open' or (m.corrects is null and (m.sealed_at is null or exists (select 1 from public.diary_under(m.id) c where c.sealed_at is null))))   -- 116: not sealed yet
       and (per is null or exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.contact_id = per))
       and (led is null or exists (select 1 from public.crm_communication_links x where x.communication_id = m.id and x.lead_id = led))
       and (pro is null or exists (select 1 from public.crm_communication_links x left join public.leads l on l.id = x.lead_id left join public.property_offers o on o.id = x.offer_id
              where x.communication_id = m.id and pro in (x.property_id, l.property_id, o.property_id)))
       and (cardinality(ws) = 0 or not exists (select 1 from unnest(ws) w where not (coalesce(m.summary, '') ilike w or coalesce(m.subject, '') ilike w or concat_ws(' ', m.met->>'how', m.met->>'who', m.met->>'sit', m.met->>'place', m.met->>'street') ilike w
              or exists (select 1 from jsonb_array_elements(case when m.removed_at is null then public.diary_tags_json(m.id) else m.removed_kept->'tags' end) t where t->>'label' ilike w)
              or exists (select 1 from public.diary_answers a where a.communication_id = m.id and a.answer ilike w))))
     order by m.occurred_at desc, m.id desc limit n + 1);
  return jsonb_build_object('entries', (select coalesce(jsonb_agg(public.diary_json(x.id, false) order by x.o), '[]'::jsonb) from unnest(ids) with ordinality x(id, o) where x.o <= n),
    'more', cardinality(ids) > n,
    'deleted', (select count(*) from public.crm_communications m where m.removed_at is not null and not exists (select 1 from public.crm_communications c where c.id = m.corrects and c.removed_at is not null)),   -- 116
    'to_approve', (select count(*) from (select distinct on (a.communication_id) a.communication_id, a.approved_at from public.diary_accounts a order by a.communication_id, a.version desc) z
      where z.approved_at is null and not exists (select 1 from public.crm_communications m where m.id = z.communication_id and m.removed_at is not null)));   -- 116
end $$;

-- 109's, with one sentence that fits: the words can have changed too
create or replace function public.agent_diary_account_approve(p_account uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.diary_accounts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.diary_accounts where id = p_account;
  if a.id is null then raise exception 'Account not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || a.communication_id));
  select * into a from public.diary_accounts where id = p_account;
  if exists (select 1 from public.crm_communications m where m.id = a.communication_id and m.removed_at is not null) then raise exception 'This entry has been deleted. Put it back first'; end if;   -- 116
  if a.approved_at is not null then return public.diary_json(a.communication_id, true); end if;
  if exists (select 1 from public.diary_accounts x where x.communication_id = a.communication_id and x.version > a.version) then raise exception 'There is a newer version. Open it and try again'; end if;
  if a.basis <> public.diary_basis(a.communication_id) then raise exception 'You have added to this entry, or changed it, since the account was written. Write it up again, or edit it, then approve it'; end if;
  update public.diary_accounts set approved_at = now(), approved_by = coalesce(auth.jwt()->>'email', 'agent') where id = a.id;
  return public.diary_json(a.communication_id, true);
end $$;

-- 109's, without what he has deleted
create or replace function public.diary_ai_inputs(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m public.crm_communications;
begin
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  if m.removed_at is not null then raise exception 'This entry has been deleted. Put it back first'; end if;   -- 116
  return jsonb_build_object('channel', m.channel, 'recorded', to_char(m.created_at at time zone 'Pacific/Auckland', 'FMDay FMDD FMMonth YYYY, FMHH12:MIam'),   -- (R1) so a late note is never called one made at the time
    'days_late', greatest(0, (m.created_at at time zone 'Pacific/Auckland')::date - (m.occurred_at at time zone 'Pacific/Auckland')::date),
    'version', coalesce((select max(version) from public.diary_accounts where communication_id = m.id), 0), 'happened', to_char(m.occurred_at at time zone 'Pacific/Auckland', case when m.day_only then 'FMDay FMDD FMMonth YYYY' else 'FMDay FMDD FMMonth YYYY, FMHH12:MIam' end),
    'words', coalesce(m.summary, ''), 'basis', public.diary_basis(m.id),
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('question', a.question, 'answer', a.answer) order by a.at, a.batch, a.n), '[]'::jsonb) from public.diary_answers a
        where a.communication_id = m.id or a.communication_id in (select c.id from public.diary_under(m.id) c)),   -- (R1)
    'corrections', (select coalesce(jsonb_agg(coalesce(c.summary, '') order by c.created_at, c.id), '[]'::jsonb) from public.diary_under(m.id) c));   -- 116
end $$;

-- the search over everything (114) reads entries directly: the one line more it needs goes into it as it stands, whoever changed it last
do $x$ declare d text; a text := 'from public.crm_communications m),'; begin
  if to_regprocedure('public.search_rows()') is null then raise exception 'The search (114) goes live before this one: put on afterwards, it would find deleted entries'; end if;
  d := pg_get_functiondef('public.search_rows()'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'A function this migration changes has changed since it was written. Bring its new lines in first'; end if;
  execute replace(d, a, 'from public.crm_communications m where m.removed_at is null),   -- 116');
end $x$;

-- ── 3. Changing an open entry ─────────────────────────────────────────────────────────────────────
-- the boxes of an entry as the page shows them: New Zealand's day and clock; no time when he gave none
create function public.diary_boxes(m public.crm_communications) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('words', coalesce(m.summary, ''), 'how', m.channel, 'day', to_char(m.occurred_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'),
    'time', case when m.day_only then '' else to_char(m.occurred_at at time zone 'Pacific/Auckland', 'HH24:MI') end)
$$;

-- when he was last in touch with someone, by the entries about them. A note to self, a sighting, a correction and a report not sent after all never count
create function public.diary_last_touch(p_contact uuid) returns timestamptz language sql stable security definer set search_path = public as $$
  select max(y.occurred_at) from public.crm_communications y where y.corrects is null and y.channel not in ('note', 'sighting') and y.direction is distinct from 'internal'
    and not exists (select 1 from public.crm_communications z where z.corrects = y.id and z.source = 'area_report')
    and exists (select 1 from public.crm_communication_links l where l.communication_id = y.id and l.contact_id = p_contact)
$$;
-- "Not sent after all" on an area report put back the "last in touch" it remembered from when it was sent. That call can have been moved or deleted since, or
-- put back, so now it is worked out from the entries that stand (its own is corrected by then, so it doesn't count)
do $x$ declare d text; a text := 'set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))'; begin
  d := pg_get_functiondef('public.agent_area_report_sent(uuid,text,boolean)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'A function this migration changes has changed since it was written. Bring its new lines in first'; end if;
  execute replace(d, a, 'set last_contacted_at = public.diary_last_touch(cid)');
end $x$;

-- p: the boxes that changed ({words, how, day, time}; time '' = no time noted). p_was: what each held when he began on it: one that another device has
-- changed since comes back in stale, and nothing is kept until he chooses. p_visit: the page's key for this visit. As the shared keeper asks (113):
-- {ok: true, now, entry} or {ok: false, stale}
create function public.agent_diary_edit(p_id uuid, p jsonb, p_was jsonb, p_visit uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_communications; n public.crm_communications; b jsonb; k text; st jsonb := '{}'; tags jsonb; d date; t text; who text := coalesce(auth.jwt()->>'email', 'agent'); nz date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or p_visit is null then raise exception 'Nothing to save'; end if;
  if exists (select 1 from jsonb_each(p) x where x.key not in ('words', 'how', 'day', 'time') or jsonb_typeof(x.value) not in ('string', 'null')) then raise exception 'Nothing to save'; end if;
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || coalesce(m.corrects, m.id)));   -- its account can't be approved, nor the entry sealed, while this is on its way in
  -- the people whose "last in touch" may move, taken with the rest and never waited for (portal-db-locking), before the entry itself
  if p ? 'how' or p ? 'day' or p ? 'time' then
    for i in 1 .. 4 loop
      tags := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diary_tags_json(p_id)) x where x->>'kind' = 'person' and x->>'id' is not null);
      perform public.diary_take(tags, null);
      exit when tags = (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diary_tags_json(p_id)) x where x->>'kind' = 'person' and x->>'id' is not null);
      if i = 4 then raise exception 'Busy, try again'; end if;
    end loop;
  end if;
  select * into m from public.crm_communications where id = p_id for no key update;
  if m.removed_at is not null then raise exception 'This entry has been deleted. Put it back first'; end if;
  if m.sealed_at is not null then raise exception 'This entry is sealed, so it can''t be changed. Add a correction instead'; end if;
  if m.source = 'area_report' then raise exception 'The portal filed this line, so its words stay as they are'; end if;
  if (m.met is not null or m.corrects is not null) and (p - 'words') <> '{}'::jsonb then raise exception 'Only the words can be changed on this one'; end if;
  b := public.diary_boxes(m);
  for k in select jsonb_object_keys(p) loop
    if not p_was ? k then raise exception 'Say what was there before'; end if;
    if coalesce(p_was->>k, '') <> b->>k and coalesce(p->>k, '') <> b->>k then st := st || jsonb_build_object(k, b->k); end if;
  end loop;
  if st <> '{}'::jsonb then return jsonb_build_object('ok', false, 'stale', st); end if;

  n := m;
  if p ? 'words' then n.summary := nullif(public.diary_words(p->>'words', 20000), ''); end if;
  if p ? 'how' and p->>'how' is distinct from m.channel then
    if coalesce(p->>'how', '') not in ('call', 'meeting', 'sms', 'email', 'open_home', 'door_knock', 'letter', 'note', 'direct_message', 'sighting', 'other') then raise exception 'Choose how'; end if;
    n.channel := p->>'how'; n.direction := case when n.channel in ('note', 'sighting') then 'internal' when m.channel not in ('note', 'sighting') then m.direction
      else coalesce((select e.direction from public.diary_earlier e where e.communication_id = p_id and e.channel not in ('note', 'sighting') order by e.at desc, e.id limit 1), 'out') end;   -- back from a note to self: the way it went before
  end if;
  if n.summary is null and (n.channel in ('note', 'other') or m.corrects is not null) then raise exception 'Write a few words first'; end if;
  if (p ? 'day' and p->>'day' is distinct from b->>'day') or (p ? 'time' and coalesce(p->>'time', '') <> b->>'time') then
    k := case when p ? 'day' then coalesce(p->>'day', '') else b->>'day' end; t := case when p ? 'time' then coalesce(p->>'time', '') else b->>'time' end;
    if k !~ '^\d{4}-\d{2}-\d{2}$' or (t <> '' and t !~ '^([01]\d|2[0-3]):[0-5]\d$') then raise exception 'Check the date'; end if;
    begin d := k::date; exception when others then raise exception 'Check the date'; end;
    if d > nz then raise exception 'That date is in the future'; end if;
    if d < date '1990-01-01' then raise exception 'Check the date'; end if;
    n.day_only := t = '';
    -- never later than when he wrote it down, as 109 has it (two minutes' grace, for a clock that is a little out)
    if d > (m.created_at at time zone 'Pacific/Auckland')::date then raise exception 'That is after you wrote this down. Write a new entry for it'; end if;
    if t = '' then n.occurred_at := least((d + time '12:00') at time zone 'Pacific/Auckland', m.created_at);
    else n.occurred_at := (d + t::time) at time zone 'Pacific/Auckland';
      if to_char(n.occurred_at at time zone 'Pacific/Auckland', 'HH24:MI') <> t then raise exception 'The clocks went forward that morning, so that time was skipped. Check the time'; end if;
      if n.occurred_at > m.created_at + interval '2 minutes' then raise exception 'That is after you wrote this down. Write a new entry for it'; end if;
      n.occurred_at := least(n.occurred_at, m.created_at);
    end if;
    -- a day and time it has held before: that very moment again, seconds and all, so what he puts back is put back exactly
    n.occurred_at := coalesce((select e.occurred_at from public.diary_earlier e where e.communication_id = p_id and e.day_only = n.day_only
      and date_trunc('minute', e.occurred_at) = date_trunc('minute', n.occurred_at) order by e.at, e.id limit 1), n.occurred_at);
  end if;
  if (n.summary, n.channel, n.direction, n.occurred_at, n.day_only) is not distinct from (m.summary, m.channel, m.direction, m.occurred_at, m.day_only) then
    return jsonb_build_object('ok', true, 'now', b, 'entry', public.diary_json(p_id, true)); end if;

  -- this visit takes over, or an account rests on the words there now (its own, or the entry's it corrects): how it stands goes to its history first
  if m.edited_visit is distinct from p_visit or exists (select 1 from public.diary_accounts a where a.communication_id = coalesce(m.corrects, m.id) and a.basis = public.diary_basis(a.communication_id)) then
    insert into public.diary_earlier (communication_id, visit, by, words, channel, direction, occurred_at, day_only) values (p_id, p_visit, who, coalesce(m.summary, ''), m.channel, m.direction, m.occurred_at, m.day_only);
  end if;
  update public.crm_communications set summary = n.summary, channel = n.channel, direction = n.direction, occurred_at = n.occurred_at, day_only = n.day_only, edited_at = now(), edited_visit = p_visit where id = p_id returning * into n;

  -- "last in touch" on the people it is about: put right when it came from this entry, moved on when this one is later. A note to self, a sighting, a
  -- correction and a report not sent after all never were a contact, as in 109
  if n.corrects is null and (n.occurred_at, n.channel) is distinct from (m.occurred_at, m.channel) then
    update public.crm_contacts c set last_contacted_at = case
        when c.last_contacted_at is not distinct from m.occurred_at and m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' then public.diary_last_touch(c.id)
        when n.channel not in ('note', 'sighting') and n.direction is distinct from 'internal' then greatest(coalesce(c.last_contacted_at, n.occurred_at), n.occurred_at) else c.last_contacted_at end
     where c.id in (select (x->>'id')::uuid from jsonb_array_elements(tags) x);
  end if;
  return jsonb_build_object('ok', true, 'now', public.diary_boxes(n), 'entry', public.diary_json(p_id, true));
end $$;

-- ── 4. Sealing ────────────────────────────────────────────────────────────────────────────────────
-- p_items: [{id, seen}], the entries he chose, each as he saw it. An entry is sealed with every open correction under it; one that has changed since he
-- saw it is left open and named in changed. {sealed, changed}
create function public.agent_diary_seal(p_items jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; ch jsonb := '[]'; who text := coalesce(auth.jwt()->>'email', 'agent');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 500 then raise exception 'Choose what to seal'; end if;
  if exists (select 1 from jsonb_array_elements(p_items) x where public.diary_uuid(x->>'id') is null or coalesce(x->>'seen', '') !~ '^[0-9a-f]{32}$') then raise exception 'Choose what to seal'; end if;
  for r in select m.id, m.corrects, max(x->>'seen') seen from jsonb_array_elements(p_items) x join public.crm_communications m on m.id = (x->>'id')::uuid group by m.id, m.corrects order by coalesce(m.corrects, m.id), m.id loop
    perform pg_advisory_xact_lock(hashtext('diary-entry:' || coalesce(r.corrects, r.id)));
    if not exists (select 1 from public.crm_communications c where (c.id = r.id or c.corrects = r.id) and c.sealed_at is null and c.removed_at is null) and not exists (select 1 from public.crm_communications c where c.id = r.id and c.removed_at is not null) then continue; end if;   -- sealed already
    if public.diary_seen(r.id) <> r.seen or exists (select 1 from public.crm_communications c where c.id = r.id and c.removed_at is not null) then ch := ch || to_jsonb(r.id); continue; end if;
    update public.crm_communications set sealed_at = now(), sealed_by = who where (id = r.id or corrects = r.id) and sealed_at is null and removed_at is null;
    n := n + 1;
  end loop;
  return jsonb_build_object('sealed', n, 'changed', ch);
end $$;

-- how many entries about a home are not sealed yet: those tagged with it, its leads or its offers, as its own Diary list has them
create function public.diary_open_count(p_home uuid) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.crm_communications m where m.corrects is null and m.removed_at is null
    and (m.sealed_at is null or exists (select 1 from public.diary_under(m.id) c where c.sealed_at is null))
    and exists (select 1 from public.crm_communication_links x left join public.leads l on l.id = x.lead_id left join public.property_offers o on o.id = x.offer_id
      where x.communication_id = m.id and p_home in (x.property_id, l.property_id, o.property_id))
$$;

-- The homes to offer it for: a file sold (unconditional) or settled, with entries still open. With no home named, only those he hasn't said "Not now" to
-- at this stage. With one, that home, later: true when he has. Offered only: nothing here seals anything
create function public.agent_diary_seal_offers(p_home uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'address', q.address, 'stage', q.stage, 'stage_at', q.stage_at, 'open', q.n, 'later', q.later) order by q.stage_at desc, q.id), '[]'::jsonb) from (
    select p.id, p.address, p.stage, p.stage_at, public.diary_open_count(p.id) n,
      exists (select 1 from public.property_events e where e.property_id = p.id and e.kind = 'diary_seal_later' and e.at >= p.stage_at) later
      from public.properties p where p.stage in ('sold', 'settled') and not p.profile_only and (p_home is null or p.id = p_home) and not public.property_is_removed(p.id)) q
    where q.n > 0 and (p_home is not null or not q.later));
end $$;
create function public.agent_diary_seal_later(p_home uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare pr public.properties;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into pr from public.properties where id = p_home for key share;
  if pr.id is null then raise exception 'Property not found'; end if;
  if pr.stage not in ('sold', 'settled') then raise exception 'That property isn''t sold'; end if;
  if not exists (select 1 from public.property_events e where e.property_id = p_home and e.kind = 'diary_seal_later' and e.at >= pr.stage_at) then
    insert into public.property_events (property_id, actor, kind, detail) values (p_home, coalesce(auth.jwt()->>'email', 'agent'), 'diary_seal_later', jsonb_build_object('stage', pr.stage));
  end if;
  return public.agent_diary_seal_offers();
end $$;

-- ── 5. Deleting an open entry, and putting it back ─────────────────────────────────────────────────
-- every record these entries touch: what they are tagged with, who each person is kept as now, and anyone tagged before a tag fix (109 leaves the date of
-- the entry on them as "last in touch")
create function public.diary_touches(p_ids uuid[]) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(distinct jsonb_build_object('kind', k.kind, 'id', k.id)), '[]'::jsonb) from (
    select v.kind, v.id from public.crm_communication_links x, lateral (values ('person', x.contact_id), ('person', public.person_kept(x.contact_id)), ('property', x.property_id), ('lead', x.lead_id), ('offer', x.offer_id)) v(kind, id)
      where x.communication_id = any (p_ids)
    union select 'person', public.person_kept(public.diary_uuid(b->>'id')) from public.diary_tag_changes c, jsonb_array_elements(c.before) b where c.communication_id = any (p_ids) and b->>'kind' = 'person') k where k.id is not null
$$;
-- p_seen: the fingerprint it was shown with (diary_seen): one that has changed since isn't deleted until he has read it. A correction can go on its own.
-- {deleted, changed, entry}
create function public.agent_diary_delete(p_id uuid, p_seen text) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_communications; t public.crm_tasks; ids uuid[]; z uuid; tags jsonb; now_ jsonb; ld uuid; ld2 uuid; kept jsonb; at_ timestamptz; who text := coalesce(auth.jwt()->>'email', 'agent');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || coalesce(m.corrects, m.id)));   -- nothing is sealed, changed, approved or added under it while it goes
  for z in select c.id from public.crm_communications c where c.id = p_id or c.corrects = p_id order by c.id loop perform pg_advisory_xact_lock(hashtext('diary-entry:' || z)); end loop;   -- nor a correction's own tags put right
  select * into m from public.crm_communications where id = p_id;
  if m.removed_at is not null then return jsonb_build_object('deleted', true, 'changed', false, 'entry', public.diary_json(p_id, true)); end if;   -- the same tap again
  if m.sealed_at is not null then raise exception 'This entry is sealed, so it can''t be deleted. Add a correction instead'; end if;
  if m.source = 'area_report' then raise exception 'The portal filed this line, so it can''t be deleted'; end if;
  if exists (select 1 from public.diary_under(p_id) c where c.sealed_at is not null) then raise exception 'A correction under this entry is sealed, so it can''t be deleted'; end if;
  if p_seen is distinct from public.diary_seen(p_id) then return jsonb_build_object('deleted', false, 'changed', true, 'entry', public.diary_json(p_id, true)); end if;
  ids := array(select p_id union all select c.id from public.diary_under(p_id) c);
  -- everything it is about, its tags and its reminder, never waited for: a join may hold the tags and want one of the records (portal-db-locking)
  for i in 1 .. 8 loop
    tags := public.diary_touches(ids);
    ld := (select y.lead_id from public.crm_tasks y where y.communication_id = p_id and y.done_at is null order by y.created_at, y.id limit 1);
    begin
      perform public.diary_take(tags, ld);
      perform 1 from public.crm_communication_links where communication_id = any (ids) order by id for update nowait;
      perform 1 from public.crm_tasks where communication_id = p_id order by id for update nowait;
      perform 1 from public.crm_communications where id = any (ids) order by id for no key update nowait;
      now_ := public.diary_touches(ids);
      ld2 := (select y.lead_id from public.crm_tasks y where y.communication_id = p_id and y.done_at is null order by y.created_at, y.id limit 1);
      exit when now_ = tags and ld2 is not distinct from ld;
    exception when lock_not_available then null;   -- all let go, and tried again
    end;
    if i = 8 then raise exception 'Busy, try again'; end if;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  -- its reminder, while it is still to do and still what he wrote. One done, or changed since, is its own by now and stays
  select y.* into t from public.crm_tasks y where y.communication_id = p_id and y.done_at is null and y.title = m.step->>'title' and (y.due_at at time zone 'Pacific/Auckland')::date = (m.step->>'due_on')::date order by y.created_at, y.id limit 1;
  at_ := clock_timestamp();   -- the one time for all that go together: it is how they come back together
  foreach z in array ids loop
    tags := public.diary_tags_json(z);
    kept := jsonb_build_object('tags', tags,
      'links', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]'::jsonb) from public.crm_communication_links x where x.communication_id = z),
      -- what each was called, for one that is gone for good before it is put back
      'names', (select coalesce(jsonb_object_agg(k.id, k.label), '{}'::jsonb) from (select distinct on (k.id) k.id, g->>'label' as label from public.crm_communication_links x,
          lateral (values ('person', x.contact_id, public.person_kept(x.contact_id)), ('property', x.property_id, x.property_id), ('lead', x.lead_id, x.lead_id), ('offer', x.offer_id, x.offer_id)) k(kind, id, shown)
          join jsonb_array_elements(tags) g on g->>'kind' = k.kind and g->>'id' = k.shown::text where x.communication_id = z and k.id is not null) k),
      'step', case when z = p_id and t.id is not null then to_jsonb(t) end);
    update public.crm_communications set removed_at = at_, removed_by = who, removed_kept = kept where id = z;
    delete from public.crm_communication_links where communication_id = z;
  end loop;
  if t.id is not null then delete from public.crm_tasks where id = t.id; end if;
  -- "last in touch" on the people it was about, when it came from this entry: the contact before it, or none
  if m.corrects is null and m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' then
    update public.crm_contacts c set last_contacted_at = public.diary_last_touch(c.id) where c.last_contacted_at = m.occurred_at and c.id in (select (g->>'id')::uuid from jsonb_array_elements(now_) g where g->>'kind' = 'person');
  end if;
  return jsonb_build_object('deleted', true, 'changed', false, 'entry', public.diary_json(p_id, true));
end $$;

-- a link that came off a deleted entry, as it goes back on: each one it names as it is kept now (a person joined to another since, a home or lead that was
-- taken over), or its name only when that record is gone for good, as 109 leaves it on an entry that wasn't deleted
create function public.diary_link_back(p_link jsonb, p_names jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare k record; c jsonb; o jsonb := p_link;
begin
  for k in select * from (values ('contact_id', 'person'), ('property_id', 'property'), ('lead_id', 'lead'), ('offer_id', 'offer')) v(col, kind) loop
    if p_link->>k.col is null then continue; end if;
    c := public.diary_tags_clean(jsonb_build_array(jsonb_build_object('kind', k.kind, 'id', p_link->>k.col, 'label', p_names->>(p_link->>k.col))))->0;
    o := o || jsonb_build_object(k.col, c->'id');
    if c->>'id' is null then o := o || jsonb_build_object('gone', coalesce(o->'gone', '{}'::jsonb) || jsonb_build_object(k.kind, c->>'label')); end if;
  end loop;
  return o;
end $$;

-- {back, entry}
create function public.agent_diary_put_back(p_id uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_communications; ids uuid[]; z uuid; ls jsonb; ls2 jsonb; st jsonb; tags jsonb; ld uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || coalesce(m.corrects, m.id)));
  select * into m from public.crm_communications where id = p_id;
  if m.removed_at is null then return jsonb_build_object('back', true, 'entry', public.diary_json(p_id, true)); end if;   -- the same tap again
  if exists (select 1 from public.crm_communications c where c.id = m.corrects and c.removed_at is not null) then raise exception 'The entry this corrects has been deleted too. Put that back first'; end if;
  ids := array(select p_id union all select c.id from public.diary_under(p_id) c);   -- those that went with it, not one he had deleted before
  for i in 1 .. 4 loop   -- read, take, read again: a person joined or a record removed in between is seen
    ls := (select coalesce(jsonb_agg(q.l order by q.n), '[]'::jsonb) from (select public.diary_link_back(x.l, c.removed_kept->'names') l, row_number() over () n from public.crm_communications c cross join lateral jsonb_array_elements(c.removed_kept->'links') with ordinality x(l, o) where c.id = any (ids)) q);
    st := case when jsonb_typeof(m.removed_kept->'step') = 'object' then public.diary_link_back(m.removed_kept->'step', m.removed_kept->'names') end; ld := (st->>'lead_id')::uuid;
    tags := (select coalesce(jsonb_agg(distinct jsonb_build_object('kind', k.kind, 'id', x->k.col)), '[]'::jsonb) from jsonb_array_elements(ls || coalesce(jsonb_build_array(st), '[]'::jsonb)) x,
      lateral (values ('contact_id', 'person'), ('property_id', 'property'), ('lead_id', 'lead'), ('offer_id', 'offer')) k(col, kind) where x->>k.col is not null);
    perform public.diary_take(tags, ld);
    ls2 := (select coalesce(jsonb_agg(q.l order by q.n), '[]'::jsonb) from (select public.diary_link_back(x.l, c.removed_kept->'names') l, row_number() over () n from public.crm_communications c cross join lateral jsonb_array_elements(c.removed_kept->'links') with ordinality x(l, o) where c.id = any (ids)) q);
    exit when ls2 = ls and (st is null or public.diary_link_back(m.removed_kept->'step', m.removed_kept->'names') = st);
    if i = 4 then raise exception 'Busy, try again'; end if;
  end loop;
  update public.crm_communications set removed_at = null, removed_by = null, removed_kept = null where id = any (ids);
  -- two that are one now (a person joined to another it also named) go back as one
  insert into public.crm_communication_links select distinct on (l.communication_id, l.contact_id, l.property_id, l.lead_id, l.offer_id, l.gone) l.* from jsonb_populate_recordset(null::public.crm_communication_links, ls) l
    order by l.communication_id, l.contact_id, l.property_id, l.lead_id, l.offer_id, l.gone, l.created_at, l.id;
  if st is not null then   -- a lead has one next step at a time: if another waits there now, this one goes beside its entry, as 109 does
    if ld is not null and exists (select 1 from public.crm_tasks y where y.lead_id = ld and y.done_at is null) then st := st || '{"lead_id": null}'; end if;
    begin insert into public.crm_tasks select * from jsonb_populate_record(null::public.crm_tasks, st);
    exception when unique_violation then insert into public.crm_tasks select * from jsonb_populate_record(null::public.crm_tasks, st || '{"lead_id": null}'); end;   -- one put there at this very moment
  end if;
  if m.corrects is null and m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' then
    update public.crm_contacts set last_contacted_at = greatest(coalesce(last_contacted_at, m.occurred_at), m.occurred_at) where id in (select contact_id from public.crm_communication_links where communication_id = p_id and contact_id is not null);
  end if;
  return jsonb_build_object('back', true, 'entry', public.diary_json(p_id, true));
end $$;

-- ── 6. Who may call what ──────────────────────────────────────────────────────────────────────────
do $x$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
      and p.proname in ('diary_seen', 'diary_boxes', 'diary_open_count', 'diary_under', 'diary_last_touch', 'diary_not_removed', 'diary_link_back', 'diary_touches', 'agent_diary_delete', 'agent_diary_put_back', 'agent_diary_edit', 'agent_diary_seal', 'agent_diary_seal_offers', 'agent_diary_seal_later') loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f.sig);
    if f.proname like 'agent\_%' then execute format('grant execute on function public.%s to authenticated', f.sig); end if;
  end loop;
end $x$;
