-- Rollback test for migration 116 (Diary entries stay open until Tim seals them). Run with onboarding/tests/seal-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: a count of
-- checks passed, then a line in CAPITALS for each that failed (none is a pass). The agent is simulated with request.jwt.claims. Made-up names only
-- ("Rb Mary Sample", "12 Rb Seal Road"); nothing is emailed, texted or sent to an AI.
-- On live: send `set local statement_timeout = '20s';` first in the same call.
do $t$
declare n_ok int := 0; n int; b jsonb; bad text := ''; r jsonb; r2 jsonb; x text; fnn text; f0 jsonb; f1 jsonb; c0 text; p0 text; b0 text; t0 int; mig text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated', 'aal', 'aal2')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated","aal":"aal2"}';
  dot uuid; eve uuid; p3 uuid; p4 uuid; l2 uuid; c2 uuid; was jsonb; was2 jsonb; now2 jsonb; links0 jsonb; row0 jsonb; k2 uuid := gen_random_uuid();
  mary uuid; ned uuid; p1 uuid; p2 uuid; l1 uuid; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; e6 uuid; c1 uuid; m1 uuid; a1 uuid; old1 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); k uuid := gen_random_uuid();
  nz date := (now() at time zone 'Pacific/Auckland')::date; yd text := to_char((now() at time zone 'Pacific/Auckland')::date - 1, 'YYYY-MM-DD'); d3 text := to_char((now() at time zone 'Pacific/Auckland')::date - 3, 'YYYY-MM-DD'); add jsonb; sig0 text; s1 text;
begin
  select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0 from public.signatures;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')), count(*) into c0, t0 from public.crm_communications m;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) into p0 from public.properties m;
  select md5(coalesce(string_agg(m.id || public.diary_basis(m.id), ',' order by m.id), '')) into b0 from public.crm_communications m;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  mig := $mig$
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

create function public.diary_under(p_entry uuid) returns setof public.crm_communications language sql stable security definer set search_path = public as $$
  select c.* from public.crm_communications c join public.crm_communications m on m.id = c.corrects where c.corrects = p_entry and c.removed_at is not distinct from m.removed_at
$$;
create function public.diary_seen(p_entry uuid) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce((select jsonb_build_array(m.summary, m.channel, m.direction, extract(epoch from m.occurred_at), m.day_only)::text from public.crm_communications m where m.id = p_entry), '')
    || '|' || coalesce((select string_agg(c.id::text || md5(coalesce(c.summary, '')), ',' order by c.id) from public.diary_under(p_entry) c), ''))
$$;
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
    'step', case when m.step is not null then m.step || coalesce((select jsonb_build_object('id', t.id, 'done_at', case when t.title = m.step->>'title' and (t.due_at at time zone 'Pacific/Auckland')::date = (m.step->>'due_on')::date then t.done_at end,   -- (R2) another step done isn't this one done
        'changed', t.title <> m.step->>'title' or (t.due_at at time zone 'Pacific/Auckland')::date <> (m.step->>'due_on')::date) from public.crm_tasks t where t.communication_id = m.id order by t.created_at limit 1),
        jsonb_build_object('id', null, 'done_at', null, 'changed', true)) end,
    'sealed_at', m.sealed_at, 'edited_at', m.edited_at, 'editable', m.sealed_at is null and m.removed_at is null and m.source is distinct from 'area_report',   -- 116
    'deleted_at', m.removed_at, 'deletable', m.sealed_at is null and m.removed_at is null and m.source is distinct from 'area_report' and not exists (select 1 from public.diary_under(m.id) c where c.sealed_at is not null),   -- 116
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

do $x$ declare d text; a text := 'from public.crm_communications m),'; begin
  if to_regprocedure('public.search_rows()') is null then raise exception 'The search (114) goes live before this one: put on afterwards, it would find deleted entries'; end if;
  d := pg_get_functiondef('public.search_rows()'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'A function this migration changes has changed since it was written. Bring its new lines in first'; end if;
  execute replace(d, a, 'from public.crm_communications m where m.removed_at is null),   -- 116');
end $x$;

create function public.diary_boxes(m public.crm_communications) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('words', coalesce(m.summary, ''), 'how', m.channel, 'day', to_char(m.occurred_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD'),
    'time', case when m.day_only then '' else to_char(m.occurred_at at time zone 'Pacific/Auckland', 'HH24:MI') end)
$$;

create function public.diary_last_touch(p_contact uuid) returns timestamptz language sql stable security definer set search_path = public as $$
  select max(y.occurred_at) from public.crm_communications y where y.corrects is null and y.channel not in ('note', 'sighting') and y.direction is distinct from 'internal'
    and not exists (select 1 from public.crm_communications z where z.corrects = y.id and z.source = 'area_report')
    and exists (select 1 from public.crm_communication_links l where l.communication_id = y.id and l.contact_id = p_contact)
$$;
do $x$ declare d text; a text := 'set last_contacted_at = greatest(r.sent_prev, (select max(y.sent_at) from public.area_reports y where y.id <> r.id and public.person_kept(y.contact_id) = cid))'; begin
  d := pg_get_functiondef('public.agent_area_report_sent(uuid,text,boolean)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'A function this migration changes has changed since it was written. Bring its new lines in first'; end if;
  execute replace(d, a, 'set last_contacted_at = public.diary_last_touch(cid)');
end $x$;

create function public.agent_diary_edit(p_id uuid, p jsonb, p_was jsonb, p_visit uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.crm_communications; n public.crm_communications; b jsonb; k text; st jsonb := '{}'; tags jsonb; d date; t text; who text := coalesce(auth.jwt()->>'email', 'agent'); nz date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' or p = '{}'::jsonb or jsonb_typeof(p_was) is distinct from 'object' or p_visit is null then raise exception 'Nothing to save'; end if;
  if exists (select 1 from jsonb_each(p) x where x.key not in ('words', 'how', 'day', 'time') or jsonb_typeof(x.value) not in ('string', 'null')) then raise exception 'Nothing to save'; end if;
  select * into m from public.crm_communications where id = p_id;
  if m.id is null then raise exception 'Entry not found'; end if;
  perform pg_advisory_xact_lock(hashtext('diary-entry:' || coalesce(m.corrects, m.id)));   -- its account can't be approved, nor the entry sealed, while this is on its way in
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
    if d > (m.created_at at time zone 'Pacific/Auckland')::date then raise exception 'That is after you wrote this down. Write a new entry for it'; end if;
    if t = '' then n.occurred_at := least((d + time '12:00') at time zone 'Pacific/Auckland', m.created_at);
    else n.occurred_at := (d + t::time) at time zone 'Pacific/Auckland';
      if to_char(n.occurred_at at time zone 'Pacific/Auckland', 'HH24:MI') <> t then raise exception 'The clocks went forward that morning, so that time was skipped. Check the time'; end if;
      if n.occurred_at > m.created_at + interval '2 minutes' then raise exception 'That is after you wrote this down. Write a new entry for it'; end if;
      n.occurred_at := least(n.occurred_at, m.created_at);
    end if;
    n.occurred_at := coalesce((select e.occurred_at from public.diary_earlier e where e.communication_id = p_id and e.day_only = n.day_only
      and date_trunc('minute', e.occurred_at) = date_trunc('minute', n.occurred_at) order by e.at, e.id limit 1), n.occurred_at);
  end if;
  if (n.summary, n.channel, n.direction, n.occurred_at, n.day_only) is not distinct from (m.summary, m.channel, m.direction, m.occurred_at, m.day_only) then
    return jsonb_build_object('ok', true, 'now', b, 'entry', public.diary_json(p_id, true)); end if;

  if m.edited_visit is distinct from p_visit or exists (select 1 from public.diary_accounts a where a.communication_id = coalesce(m.corrects, m.id) and a.basis = public.diary_basis(a.communication_id)) then
    insert into public.diary_earlier (communication_id, visit, by, words, channel, direction, occurred_at, day_only) values (p_id, p_visit, who, coalesce(m.summary, ''), m.channel, m.direction, m.occurred_at, m.day_only);
  end if;
  update public.crm_communications set summary = n.summary, channel = n.channel, direction = n.direction, occurred_at = n.occurred_at, day_only = n.day_only, edited_at = now(), edited_visit = p_visit where id = p_id returning * into n;

  if n.corrects is null and (n.occurred_at, n.channel) is distinct from (m.occurred_at, m.channel) then
    update public.crm_contacts c set last_contacted_at = case
        when c.last_contacted_at is not distinct from m.occurred_at and m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' then public.diary_last_touch(c.id)
        when n.channel not in ('note', 'sighting') and n.direction is distinct from 'internal' then greatest(coalesce(c.last_contacted_at, n.occurred_at), n.occurred_at) else c.last_contacted_at end
     where c.id in (select (x->>'id')::uuid from jsonb_array_elements(tags) x);
  end if;
  return jsonb_build_object('ok', true, 'now', public.diary_boxes(n), 'entry', public.diary_json(p_id, true));
end $$;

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

create function public.diary_open_count(p_home uuid) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.crm_communications m where m.corrects is null and m.removed_at is null
    and (m.sealed_at is null or exists (select 1 from public.diary_under(m.id) c where c.sealed_at is null))
    and exists (select 1 from public.crm_communication_links x left join public.leads l on l.id = x.lead_id left join public.property_offers o on o.id = x.offer_id
      where x.communication_id = m.id and p_home in (x.property_id, l.property_id, o.property_id))
$$;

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

create function public.diary_touches(p_ids uuid[]) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(distinct jsonb_build_object('kind', k.kind, 'id', k.id)), '[]'::jsonb) from (
    select v.kind, v.id from public.crm_communication_links x, lateral (values ('person', x.contact_id), ('person', public.person_kept(x.contact_id)), ('property', x.property_id), ('lead', x.lead_id), ('offer', x.offer_id)) v(kind, id)
      where x.communication_id = any (p_ids)
    union select 'person', public.person_kept(public.diary_uuid(b->>'id')) from public.diary_tag_changes c, jsonb_array_elements(c.before) b where c.communication_id = any (p_ids) and b->>'kind' = 'person') k where k.id is not null
$$;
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
  select y.* into t from public.crm_tasks y where y.communication_id = p_id and y.done_at is null and y.title = m.step->>'title' and (y.due_at at time zone 'Pacific/Auckland')::date = (m.step->>'due_on')::date order by y.created_at, y.id limit 1;
  at_ := clock_timestamp();   -- the one time for all that go together: it is how they come back together
  foreach z in array ids loop
    tags := public.diary_tags_json(z);
    kept := jsonb_build_object('tags', tags,
      'links', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]'::jsonb) from public.crm_communication_links x where x.communication_id = z),
      'names', (select coalesce(jsonb_object_agg(k.id, k.label), '{}'::jsonb) from (select distinct on (k.id) k.id, g->>'label' as label from public.crm_communication_links x,
          lateral (values ('person', x.contact_id, public.person_kept(x.contact_id)), ('property', x.property_id, x.property_id), ('lead', x.lead_id, x.lead_id), ('offer', x.offer_id, x.offer_id)) k(kind, id, shown)
          join jsonb_array_elements(tags) g on g->>'kind' = k.kind and g->>'id' = k.shown::text where x.communication_id = z and k.id is not null) k),
      'step', case when z = p_id and t.id is not null then to_jsonb(t) end);
    update public.crm_communications set removed_at = at_, removed_by = who, removed_kept = kept where id = z;
    delete from public.crm_communication_links where communication_id = z;
  end loop;
  if t.id is not null then delete from public.crm_tasks where id = t.id; end if;
  if m.corrects is null and m.channel not in ('note', 'sighting') and m.direction is distinct from 'internal' then
    update public.crm_contacts c set last_contacted_at = public.diary_last_touch(c.id) where c.last_contacted_at = m.occurred_at and c.id in (select (g->>'id')::uuid from jsonb_array_elements(now_) g where g->>'kind' = 'person');
  end if;
  return jsonb_build_object('deleted', true, 'changed', false, 'entry', public.diary_json(p_id, true));
end $$;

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

do $x$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
      and p.proname in ('diary_seen', 'diary_boxes', 'diary_open_count', 'diary_under', 'diary_last_touch', 'diary_not_removed', 'diary_link_back', 'diary_touches', 'agent_diary_delete', 'agent_diary_put_back', 'agent_diary_edit', 'agent_diary_seal', 'agent_diary_seal_offers', 'agent_diary_seal_later') loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f.sig);
    if f.proname like 'agent\_%' then execute format('grant execute on function public.%s to authenticated', f.sig); end if;
  end loop;
end $x$;
  $mig$;

  -- 0. it stops, and says why, when a function it replaces isn't the one it was written from
  for fnn in select unnest(array['guard_diary_entry()', 'diary_basis(uuid)', 'diary_json(uuid,boolean)', 'agent_diary_list(jsonb)', 'agent_diary_account_approve(uuid)', 'diary_ai_inputs(uuid)']) loop
    x := ''; begin execute 'alter function public.' || fnn || ' cost 77'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    if coalesce((x like 'A function this migration replaces has changed%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('stops when ' || fnn || ' has changed'); end if;
  end loop;
  -- and when the two it puts a line into have moved on, or the search isn't there yet
  foreach fnn in array array['search_rows()|from public.crm_communications m)|from public.crm_communications  m)', 'agent_area_report_sent(uuid,text,boolean)|greatest(r.sent_prev, (|greatest( r.sent_prev, ('] loop
    x := ''; begin execute replace(pg_get_functiondef(('public.' || split_part(fnn, '|', 1))::regprocedure), split_part(fnn, '|', 2), split_part(fnn, '|', 3)); execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    if coalesce((x like 'A function this migration changes has changed%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('stops when ' || split_part(fnn, '|', 1) || ' has changed'); end if;
  end loop;
  x := ''; begin execute 'alter function public.search_rows() rename to search_rows_rb'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end; if coalesce((x like 'The search (114) goes live before%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('stops when the search isn''t there'); end if;
  execute mig;

  -- 1. nothing already there changed: every entry as it was, open, and its account still good
  if coalesce((c0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'sealed_at' - 'sealed_by' - 'edited_at' - 'edited_visit' - 'removed_at' - 'removed_by' - 'removed_kept')::text, ',' order by m.id), '')) from public.crm_communications m)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every entry is as it was'); end if;
  if coalesce((p0 = (select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) from public.properties m)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every property is as it was'); end if;
  if coalesce(((select count(*) from public.crm_communications where sealed_at is null and edited_at is null) = t0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every one is open'); end if;
  if coalesce((b0 = (select md5(coalesce(string_agg(m.id || public.diary_basis(m.id), ',' order by m.id), '')) from public.crm_communications m)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every print an account rests on is the same'); end if;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  if coalesce((f1 @> (f0 - '{guard_diary_entry(),"diary_basis(uuid)","diary_json(uuid,boolean)",agent_diary_list(jsonb),agent_diary_account_approve(uuid),diary_ai_inputs(uuid),search_rows(),"agent_area_report_sent(uuid,text,boolean)"}'::text[])), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(((select bool_and(right(f1->>z, -32) = right(f0->>z, -32) and f1->>z <> f0->>z) from unnest(array['guard_diary_entry()', 'diary_basis(uuid)', 'diary_json(uuid,boolean)', 'agent_diary_list(jsonb)', 'agent_diary_account_approve(uuid)', 'diary_ai_inputs(uuid)']) z)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the six replaced keep who may call them'); end if;
  if coalesce(((select count(*) from jsonb_object_keys(f1)) = (select count(*) from jsonb_object_keys(f0)) + 14), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('fourteen new functions'); end if;

  -- 2. who may do what
  for fnn in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('diary_seen', 'diary_boxes', 'diary_open_count', 'agent_diary_edit', 'agent_diary_seal', 'agent_diary_seal_offers', 'agent_diary_seal_later', 'diary_under', 'diary_last_touch', 'diary_not_removed', 'diary_link_back', 'diary_touches', 'agent_diary_delete', 'agent_diary_put_back') loop
    if coalesce((not has_function_privilege('anon', fnn, 'execute') and not has_function_privilege('service_role', fnn, 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(fnn || ' closed to a visitor and the service role'); end if;
    if coalesce((has_function_privilege('authenticated', fnn, 'execute') = (fnn like 'agent\_%')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(fnn || ' for the right role'); end if;
  end loop;
  for x in select unnest(array['crm_communications', 'diary_earlier']) loop
    if coalesce((not has_table_privilege('anon', 'public.' || x, 'select, insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.' || x, 'insert, update, delete, truncate') and not has_table_privilege('service_role', 'public.' || x, 'insert, update, delete, truncate')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper(x || ' is written only by the functions'); end if;
  end loop;
  if coalesce(((select relrowsecurity from pg_class where oid = 'public.diary_earlier'::regclass)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('row level security on the earlier wordings'); end if;

  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into mary;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ned Sample', 'Rb Ned Sample') returning id into ned;
  insert into public.properties (address) values ('12 Rb Seal Road') returning id into p1;
  insert into public.properties (address) values ('14 Rb Seal Road') returning id into p2;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '12 Rb Seal Road', p1, mary) returning id into l1;

  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_diary_edit(k, '{"words":"x"}', '{"words":""}', v1); bad := bad || E'\n' || upper('a stranger edits') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger edits') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_seal('[]'); bad := bad || E'\n' || upper('a stranger seals') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger seals') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_seal_offers(); bad := bad || E'\n' || upper('a stranger is offered') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger is offered') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_seal_later(p1); bad := bad || E'\n' || upper('a stranger says not now') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger says not now') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_delete(k, 'x'); bad := bad || E'\n' || upper('a stranger deletes') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger deletes') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_put_back(k); bad := bad || E'\n' || upper('a stranger puts back') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger puts back') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 3. saved is open: the words, how and when can change, and what was there is kept
  add := jsonb_build_object('client_key', k, 'channel', 'call', 'words', E'Mary said 600.\nShe is keen.', 'on', yd, 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1)));
  r := public.agent_diary_add(add); e1 := (r->>'id')::uuid;
  if coalesce((r->>'sealed_at' is null and (r->>'editable')::boolean and (r->>'to_seal')::boolean and r->'earlier' = '[]'::jsonb and r->>'edited_at' is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a new entry is open'); end if;
  s1 := r->>'seen';
  r := public.agent_diary_edit(e1, jsonb_build_object('words', E'Mary said 620.\nShe is keen.'), jsonb_build_object('words', E'Mary said 600.\nShe is keen.'), v1);
  if coalesce(((r->>'ok')::boolean and r->'now'->>'words' = E'Mary said 620.\nShe is keen.' and r->'entry'->>'words' = E'Mary said 620.\nShe is keen.'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its words change'); end if;
  if coalesce((jsonb_array_length(r->'entry'->'earlier') = 1 and r->'entry'->'earlier'->0->>'words' = E'Mary said 600.\nShe is keen.' and r->'entry'->'earlier'->0->>'channel' = 'call'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the first wording is kept'); end if;
  if coalesce((r->'entry'->>'edited_at' is not null and r->'entry'->>'recorded_at' = (public.agent_diary_get(e1))->>'recorded_at' and r->'entry'->>'seen' <> s1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it says it was changed, and when it was recorded stays'); end if;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 630."}', jsonb_build_object('words', E'Mary said 620.\nShe is keen.'), v1);
  if coalesce((jsonb_array_length(r->'entry'->'earlier') = 1 and r->'entry'->'earlier'->0->>'words' like 'Mary said 600%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('saving as he types in one visit keeps one earlier wording'); end if;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 630."}', v2);
  if coalesce((jsonb_array_length(r->'entry'->'earlier') = 2 and r->'entry'->'earlier'->0->>'words' = 'Mary said 630.' and r->'entry'->'earlier'->1->>'words' like 'Mary said 600%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next visit keeps the next'); end if;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 640."}', gen_random_uuid());
  if coalesce(((r->>'ok')::boolean and jsonb_array_length(r->'entry'->'earlier') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same words again keep nothing'); end if;
  -- two devices taking turns: every wording one takes over from the other is kept, and none can be written over behind the functions
  r := public.agent_diary_edit(e1, '{"words":"Mary said 641."}', '{"words":"Mary said 640."}', v1); r := public.agent_diary_edit(e1, '{"words":"Mary said 642."}', '{"words":"Mary said 641."}', v2);
  r := public.agent_diary_edit(e1, '{"words":"Mary said 643."}', '{"words":"Mary said 642."}', v1);
  begin execute format('update public.crm_communications set summary = ''x'', edited_at = now(), edited_visit = %L where id = %L', v2, e1); bad := bad || E'\n' || upper('the owner, a visit whose kept wording isn''t the one there now') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, a visit whose kept wording isn''t the one there now') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 643."}', v2);
  if coalesce(((select array_agg(z->>'words' order by o) from jsonb_array_elements(r->'entry'->'earlier') with ordinality q(z, o))[1:4] = array['Mary said 643.', 'Mary said 642.', 'Mary said 641.', 'Mary said 640.']), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('phone and laptop in turn: every wording is kept'); end if;
  -- another device was there first
  r := public.agent_diary_edit(e1, '{"words":"From the laptop"}', '{"words":"Mary said 600."}', gen_random_uuid());
  if coalesce((not (r->>'ok')::boolean and r->'stale' = '{"words":"Mary said 640."}' and (public.agent_diary_get(e1))->>'words' = 'Mary said 640.'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('words another device changed since are never written over'); end if;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 600."}', gen_random_uuid());
  if coalesce(((r->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same words from both are no clash'); end if;
  -- the phone sends the first save again: still the one entry, as it now stands
  r := public.agent_diary_add(add);
  if coalesce(((r->>'id')::uuid = e1 and (r->>'existing')::boolean and not (r->>'differs')::boolean and r->>'words' = 'Mary said 640.'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a late resend of the first save changes nothing'); end if;
  begin perform public.agent_diary_edit(e1, '{}', '{}', v1); bad := bad || E'\n' || upper('no boxes') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no boxes') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"summary":"x"}', '{"summary":""}', v1); bad := bad || E'\n' || upper('a box it doesn''t have') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a box it doesn''t have') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"words":{"a":1}}', '{"words":""}', v1); bad := bad || E'\n' || upper('words that are not words') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('words that are not words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"words":"x"}', '{}', v1); bad := bad || E'\n' || upper('not saying what was there') || ' WAS ALLOWED'; exception when others then if position('Say what was there before' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not saying what was there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"words":"x"}', '{"words":""}', null); bad := bad || E'\n' || upper('no visit') || ' WAS ALLOWED'; exception when others then if position('Nothing to save' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no visit') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(gen_random_uuid(), '{"words":"x"}', '{"words":""}', v1); bad := bad || E'\n' || upper('an entry that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Entry not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, jsonb_build_object('words', repeat('x', 20001)), '{"words":"Mary said 640."}', v1); bad := bad || E'\n' || upper('too long') || ' WAS ALLOWED'; exception when others then if position('That is too long' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('too long') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 4. how and when
  if coalesce(((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last in touch is the call'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'sms', 'words', 'Rb earlier text', 'on', to_char(nz - 9, 'YYYY-MM-DD'), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary)))); e2 := (r->>'id')::uuid;
  r := public.agent_diary_edit(e1, jsonb_build_object('day', d3, 'time', '15:40'), jsonb_build_object('day', yd, 'time', ''), v2);
  if coalesce(((r->>'ok')::boolean and r->'now'->>'day' = d3 and r->'now'->>'time' = '15:40' and not (r->'entry'->>'day_only')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the day and a time'); end if;
  if coalesce(((select (occurred_at at time zone 'Pacific/Auckland')::text from public.crm_communications where id = e1) = d3 || ' 15:40:00'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept as New Zealand''s day and clock'); end if;
  if coalesce(((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last in touch follows it back'); end if;
  r := public.agent_diary_edit(e1, '{"time":""}', '{"time":"15:40"}', v2);
  if coalesce(((r->'entry'->>'day_only')::boolean and r->'now'->>'time' = '' and r->'now'->>'day' = d3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no time noted again'); end if;
  r := public.agent_diary_edit(e1, '{"how":"note"}', '{"how":"call"}', v2);
  if coalesce((r->'now'->>'how' = 'note' and r->'entry'->>'direction' = 'internal'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note to self'); end if;
  if coalesce(((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note to self was never a contact: the text before it is'); end if;
  r := public.agent_diary_edit(e1, '{"how":"meeting"}', '{"how":"note"}', v2);
  if coalesce((r->'entry'->>'direction' = 'out' and (select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and back to a meeting, a contact again'); end if;
  update public.crm_contacts set last_contacted_at = now() where id = mary;
  r := public.agent_diary_edit(e1, jsonb_build_object('day', yd), jsonb_build_object('day', d3), v2);
  if coalesce(((select last_contacted_at from public.crm_contacts where id = mary) = now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a later contact from elsewhere is left alone'); end if;
  begin perform public.agent_diary_edit(e1, jsonb_build_object('day', to_char(nz + 1, 'YYYY-MM-DD')), jsonb_build_object('day', yd), v2); bad := bad || E'\n' || upper('a day to come') || ' WAS ALLOWED'; exception when others then if position('in the future' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day to come') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"day":"2026-02-30"}', jsonb_build_object('day', yd), v2); bad := bad || E'\n' || upper('a day that never was') || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day that never was') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"day":""}', jsonb_build_object('day', yd), v2); bad := bad || E'\n' || upper('no day') || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no day') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"time":"25:00"}', '{"time":""}', v2); bad := bad || E'\n' || upper('no such time') || ' WAS ALLOWED'; exception when others then if position('Check the date' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no such time') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(e1, '{"day":"2026-09-27","time":"02:30"}', jsonb_build_object('day', yd, 'time', ''), v2); bad := bad || E'\n' || upper('the hour that was skipped') || ' WAS ALLOWED'; exception when others then if position('The clocks went forward' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the hour that was skipped') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  -- never later than he wrote it down; and "last in touch" is never something someone told him
  update public.crm_contacts set last_contacted_at = null where id = ned;
  execute 'alter table public.crm_communications disable trigger crm_communications_recorded';   -- two made up as written down days ago
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, created_at) values ('other', 'internal', now() - interval '6 days', 'Rb someone told me', 'met', now() - interval '6 days') returning id into e3;
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, created_at) values ('call', 'out', now() - interval '5 days', 'Rb rang Ned', 'lead', now() - interval '5 days') returning id into e4;
  execute 'alter table public.crm_communications enable trigger crm_communications_recorded';
  insert into public.crm_communication_links (communication_id, contact_id) values (e3, ned), (e4, ned); update public.crm_contacts set last_contacted_at = now() - interval '5 days' where id = ned;
  x := to_char((now() - interval '5 days') at time zone 'Pacific/Auckland', 'YYYY-MM-DD'); s1 := to_char((now() - interval '5 days') at time zone 'Pacific/Auckland', 'HH24:MI');
  begin perform public.agent_diary_edit(e4, jsonb_build_object('day', to_char(x::date + 2, 'YYYY-MM-DD')), jsonb_build_object('day', x), v1); bad := bad || E'\n' || upper('a day after it was written down') || ' WAS ALLOWED'; exception when others then if position('after you wrote this down' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day after it was written down') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_edit(e4, '{"time":""}', jsonb_build_object('time', s1), v1); if coalesce(((r->'entry'->>'happened_at')::timestamptz <= (r->'entry'->>'recorded_at')::timestamptz), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no time noted is never later than that either'); end if;
  r := public.agent_diary_edit(e4, jsonb_build_object('day', to_char(x::date - 20, 'YYYY-MM-DD')), jsonb_build_object('day', x), v1);
  if coalesce(((select last_contacted_at from public.crm_contacts where id = ned) = (select occurred_at from public.crm_communications where id = e4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last in touch: the call, not what someone told him since'); end if;
  begin perform public.agent_diary_edit(e1, '{"how":"fax"}', '{"how":"meeting"}', v2); bad := bad || E'\n' || upper('a way that isn''t one') || ' WAS ALLOWED'; exception when others then if position('Choose how' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a way that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_edit(e1, '{"words":""}', '{"words":"Mary said 640."}', v2); if coalesce((r->'now'->>'words' = ''), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a meeting needs no words'); end if;
  begin perform public.agent_diary_edit(e1, '{"how":"note"}', '{"how":"meeting"}', v2); bad := bad || E'\n' || upper('a note to self does') || ' WAS ALLOWED'; exception when others then if position('Write a few words first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note to self does') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 650."}', '{"words":""}', v2);

  -- 5. the account rests on what it was written from
  a1 := public.diary_account_save(e1, (public.agent_diary_get(e1))->>'basis', 0, 'Rb account.', '[]', '[]', 'rb');
  r := public.agent_diary_account_approve(a1); if coalesce((r->>'approved_at' is not null and not (r->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approved'); end if;
  r := public.agent_diary_edit(e1, '{"words":"Mary said 655."}', '{"words":"Mary said 650."}', gen_random_uuid()); if coalesce(((r->'entry'->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an approved account says the words changed since'); end if;
  r := public.agent_diary_account_edit(e1, a1, 'Rb account two.', r->'entry'->>'basis'); a1 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_edit(e1, '{"how":"call"}', '{"how":"meeting"}', gen_random_uuid());
  begin perform public.agent_diary_account_approve(a1); bad := bad || E'\n' || upper('approving it after how it happened changed') || ' WAS ALLOWED'; exception when others then if position('or changed it, since the account was written' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving it after how it happened changed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_account_edit(e1, a1, 'Rb account two.', r->'entry'->>'basis'); r := public.agent_diary_account_approve((r->'versions'->0->>'id')::uuid); if coalesce((not (r->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it still stands, and is approved'); end if;

  s1 := (public.agent_diary_get(e1))->>'words'; perform public.agent_diary_edit(e1, jsonb_build_object('words', s1 || 'x', 'time', '08:00'), jsonb_build_object('words', s1, 'time', ''), v1);
  if coalesce((((public.agent_diary_get(e1))->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed: the approved account says so'); end if;
  r := public.agent_diary_edit(e1, jsonb_build_object('words', s1, 'time', ''), jsonb_build_object('words', s1 || 'x', 'time', '08:00'), v1); if coalesce((not (r->'entry'->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put back as it was: the approved account stands'); end if;

  -- one visit, with an account approved part way through it: the words it was approved on are kept, once
  s1 := (public.agent_diary_get(e1))->>'words'; r := public.agent_diary_edit(e1, '{"words":"Rb B"}', jsonb_build_object('words', s1), v1); n := jsonb_array_length(r->'entry'->'earlier');
  r := public.agent_diary_account_edit(e1, (r->'entry'->'versions'->0->>'id')::uuid, 'Rb account three.', r->'entry'->>'basis'); r := public.agent_diary_account_approve((r->'versions'->0->>'id')::uuid);
  r := public.agent_diary_edit(e1, '{"words":"Rb C"}', '{"words":"Rb B"}', v1); r := public.agent_diary_edit(e1, '{"words":"Rb CD"}', '{"words":"Rb C"}', v1);
  if coalesce((jsonb_array_length(r->'entry'->'earlier') = n + 1 and r->'entry'->'earlier'->0->>'words' = 'Rb B' and (r->'entry'->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the words an account was approved on are kept, in the same visit too'); end if;
  r := public.agent_diary_edit(e1, jsonb_build_object('words', s1), '{"words":"Rb CD"}', v1);
  -- a clock time: changed and put back, to the very second; and an incoming call, a note to self for a moment, comes back as it was
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('call', 'in', date_trunc('minute', now() - interval '26 hours') + interval '25.8487 seconds', 'Rb they rang', 'lead') returning id into e5;
  r := public.agent_diary_get(e5); s1 := r->>'basis'; x := r->>'happened_at'; b := public.diary_boxes((select m from public.crm_communications m where m.id = e5));
  r := public.agent_diary_edit(e5, jsonb_build_object('day', d3, 'how', 'note'), jsonb_build_object('day', b->>'day', 'how', 'call'), v1); if coalesce((r->'entry'->>'direction' = 'internal' and r->'entry'->>'basis' <> s1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an incoming call, made a note on another day'); end if;
  r := public.agent_diary_edit(e5, jsonb_build_object('day', b->>'day', 'how', 'call'), jsonb_build_object('day', d3, 'how', 'note'), v1);
  if coalesce((r->'entry'->>'direction' = 'in' and (r->'entry'->>'happened_at')::timestamptz = x::timestamptz and r->'entry'->>'basis' = s1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put back: incoming, to the second, and the same print'); end if;
  -- something someone told him, moved: "last in touch" isn't touched
  update public.crm_contacts set last_contacted_at = (select occurred_at from public.crm_communications where id = e3) where id = ned;
  x := (select last_contacted_at::text from public.crm_contacts where id = ned);
  r := public.agent_diary_edit(e3, jsonb_build_object('day', to_char(nz - 12, 'YYYY-MM-DD')), jsonb_build_object('day', (public.diary_boxes((select m from public.crm_communications m where m.id = e3)))->>'day'), v1);
  if coalesce(((r->>'ok')::boolean and (select last_contacted_at::text from public.crm_contacts where id = ned) = x), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a line that was never a contact doesn''t move it'); end if;
  update public.crm_contacts set last_contacted_at = (select occurred_at from public.crm_communications where id = e4) where id = ned;

  -- 6. a correction is open too, and is sealed with its entry
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb it was 660', 'corrects', e1)); c1 := (r->>'id')::uuid;
  r := public.agent_diary_get(e1); if coalesce(((r->'corrections'->0->>'editable')::boolean and r->'corrections'->0->>'sealed_at' is null and (r->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction is open'); end if;
  s1 := r->>'basis'; r := public.agent_diary_edit(c1, '{"words":"Rb it was 665"}', '{"words":"Rb it was 660"}', gen_random_uuid());
  if coalesce(((r->>'ok')::boolean and (public.agent_diary_get(e1))->'corrections'->0->>'words' = 'Rb it was 665' and (public.agent_diary_get(e1))->>'basis' <> s1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its words change, and the account knows'); end if;
  begin perform public.agent_diary_edit(c1, '{"how":"call"}', '{"how":"note"}', v1); bad := bad || E'\n' || upper('a correction is never a call') || ' WAS ALLOWED'; exception when others then if position('Only the words' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction is never a call') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- 7. sealing: only what he saw, once, and for good
  r := public.agent_diary_get(e1); s1 := r->>'seen';
  perform public.agent_diary_edit(c1, '{"words":"Rb it was 670"}', '{"words":"Rb it was 665"}', gen_random_uuid());
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', s1)));
  if coalesce(((r2->>'sealed')::int = 0 and r2->'changed' = jsonb_build_array(e1) and (public.agent_diary_get(e1))->>'sealed_at' is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed since he saw it: not sealed'); end if;
  begin perform public.agent_diary_seal('[]'); bad := bad || E'\n' || upper('nothing chosen') || ' WAS ALLOWED'; exception when others then if position('Choose what to seal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing chosen') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1))); bad := bad || E'\n' || upper('not saying what he saw') || ' WAS ALLOWED'; exception when others then if position('Choose what to seal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not saying what he saw') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_seal('{"id":"x"}'); bad := bad || E'\n' || upper('not a list') || ' WAS ALLOWED'; exception when others then if position('Choose what to seal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a list') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', (public.agent_diary_get(e1))->>'seen'), jsonb_build_object('id', e1, 'seen', (public.agent_diary_get(e1))->>'seen'), jsonb_build_object('id', gen_random_uuid(), 'seen', s1)));
  if coalesce(((r2->>'sealed')::int = 1 and r2->'changed' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one sealed'); end if;
  r := public.agent_diary_get(e1);
  if coalesce((r->>'sealed_at' is not null and not (r->>'editable')::boolean and not (r->>'to_seal')::boolean and r->'corrections'->0->>'sealed_at' is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with the correction under it'); end if;
  if coalesce(((select sealed_by = (agent::json->>'email') from public.crm_communications where id = e1) and (select sealed_at is null from public.crm_communications where id = e2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('by him, and nothing else'); end if;
  begin perform public.agent_diary_edit(e1, '{"words":"x"}', '{"words":"Mary said 655."}', gen_random_uuid()); bad := bad || E'\n' || upper('changing a sealed entry') || ' WAS ALLOWED'; exception when others then if position('This entry is sealed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing a sealed entry') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_edit(c1, '{"words":"x"}', '{"words":"Rb it was 670"}', gen_random_uuid()); bad := bad || E'\n' || upper('changing a sealed correction') || ' WAS ALLOWED'; exception when others then if position('This entry is sealed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing a sealed correction') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', r->>'seen'))); if coalesce(((r2->>'sealed')::int = 0 and r2->'changed' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sealing it again does nothing'); end if;
  if coalesce((jsonb_array_length(r->'earlier') >= 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its earlier wordings are still there'); end if;
  r := public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'person', 'id', ned))); if coalesce((jsonb_array_length(r->'tags') = 3 and r->>'sealed_at' is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its tags can still be put right'); end if;
  r := public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"Who else?","answer":"Ned"}]'); if coalesce((jsonb_array_length(r->'answers') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a question answered'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb and one more thing', 'corrects', e1)); r := public.agent_diary_get(e1);
  if coalesce(((r->>'to_seal')::boolean and not (r->>'editable')::boolean and jsonb_array_length(r->'corrections') = 2 and (select count(*) from jsonb_array_elements(r->'corrections') z where (z->>'editable')::boolean) = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction added to a sealed entry is open'); end if;
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', r->>'seen'))); if coalesce(((r2->>'sealed')::int = 1 and not ((public.agent_diary_get(e1))->>'to_seal')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('until he seals that too'); end if;

  -- 8. the table itself holds it, whoever writes: the owner, past every function
  begin execute format('update public.crm_communications set summary = ''x'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, a sealed entry''s words') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, a sealed entry''s words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set sealed_at = null, sealed_by = null where id = %L', e1); bad := bad || E'\n' || upper('the owner, unsealing') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, unsealing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set sealed_at = now() + interval ''1 day'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, another date on the seal') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, another date on the seal') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communications where id = %L', e1); bad := bad || E'\n' || upper('the owner, deleting a sealed entry') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, deleting a sealed entry') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communications where id = %L', e2); bad := bad || E'\n' || upper('the owner, deleting an open entry') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, deleting an open entry') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set summary = ''x'' where id = %L', e2); bad := bad || E'\n' || upper('the owner, an open entry with nothing kept') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, an open entry with nothing kept') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set summary = ''x'', edited_at = now(), edited_visit = gen_random_uuid() where id = %L', e2); bad := bad || E'\n' || upper('the owner, a visit nothing was kept for') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, a visit nothing was kept for') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set created_at = now() - interval ''1 day'', edited_at = now() where id = %L', e2); bad := bad || E'\n' || upper('the owner, when it was recorded') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, when it was recorded') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set sealed_at = now(), sealed_by = ''x'', summary = ''x'' where id = %L', e2); bad := bad || E'\n' || upper('the owner, new words as it is sealed') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, new words as it is sealed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set sealed_at = now() where id = %L', e2); bad := bad || E'\n' || upper('the owner, sealed by nobody') || ' WAS ALLOWED'; exception when others then if position('crm_communications_sealed_check' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, sealed by nobody') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute 'update public.diary_earlier set words = ''x'' where true'; bad := bad || E'\n' || upper('the owner, an earlier wording') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, an earlier wording') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute 'delete from public.diary_earlier where true'; bad := bad || E'\n' || upper('the owner, deleting an earlier wording') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, deleting an earlier wording') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute 'truncate public.diary_earlier'; bad := bad || E'\n' || upper('the owner, emptying them') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, emptying them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(((select count(*) from pg_trigger where tgrelid = 'public.crm_communications'::regclass and not tgisinternal and tgenabled = 'O' and tgname in ('crm_communications_immutable', 'crm_communications_no_truncate', 'crm_communications_recorded')) = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the table''s guards are on'); end if;
  execute 'set local role authenticated';
  begin execute format('update public.crm_communications set sealed_at = now(), sealed_by = ''x'' where id = %L', e2); bad := bad || E'\n' || upper('the signed-in page, past the functions') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the signed-in page, past the functions') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute 'insert into public.diary_earlier (communication_id, visit, by, words, channel, occurred_at, day_only) select id, gen_random_uuid(), ''x'', ''x'', ''call'', now(), false from public.crm_communications limit 1'; bad := bad || E'\n' || upper('the signed-in page, an earlier wording of its own') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the signed-in page, an earlier wording of its own') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce(((select count(*) from public.diary_earlier) > 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('he can read them'); end if;
  perform set_config('request.jwt.claims', stranger, true); if coalesce(((select count(*) from public.diary_earlier) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody else can'); end if; perform set_config('request.jwt.claims', agent, true);
  execute 'reset role';

  -- 9. a meeting with chips, and a line the portal filed
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, met) values ('door_knock', 'out', now() - interval '2 days', 'Rb met at the gate', 'met', '{"how":"Door knock"}') returning id into m1;
  r := public.agent_diary_edit(m1, '{"words":"Rb met at the back gate"}', '{"words":"Rb met at the gate"}', gen_random_uuid()); if coalesce(((r->>'ok')::boolean and r->'entry'->'met'->>'how' = 'Door knock'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a meeting''s words'); end if;
  begin perform public.agent_diary_edit(m1, jsonb_build_object('day', d3), jsonb_build_object('day', yd), gen_random_uuid()); bad := bad || E'\n' || upper('not its day, which ownership is read from') || ' WAS ALLOWED'; exception when others then if position('Only the words' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not its day, which ownership is read from') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.crm_communications set met_said = '{"a":1}' where id = m1; update public.crm_communications set met_tidied_at = now() where id = m1;
  if coalesce(((select met_tidied_at is not null from public.crm_communications where id = m1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its two notes are kept as before'); end if;
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', m1, 'seen', (public.agent_diary_get(m1))->>'seen'))); update public.crm_communications set met_tidied_at = null where id = m1; if coalesce(((r2->>'sealed')::int = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and can be tidied once sealed'); end if;
  begin execute format('update public.crm_communications set met_said = ''{"b":1}'' where id = %L', m1); bad := bad || E'\n' || upper('the owner, what its save told him') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, what its save told him') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('email', 'out', now(), 'Sent an area report: Rb', 'area_report') returning id into e6;
  begin perform public.agent_diary_edit(e6, '{"words":"x"}', '{"words":"Sent an area report: Rb"}', gen_random_uuid()); bad := bad || E'\n' || upper('rewording a line the portal filed') || ' WAS ALLOWED'; exception when others then if position('The portal filed this line' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('rewording a line the portal filed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  if coalesce((not ((public.agent_diary_get(e6))->>'editable')::boolean and ((public.agent_diary_get(e6))->>'to_seal')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it can be sealed all the same'); end if;

  -- 10. the offer, once a property has sold. It never seals
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about the lead', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1)))); e3 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about both', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'property', 'id', p2)))); e4 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about the other', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p2)))); e5 := (r->>'id')::uuid;
  if coalesce(((select jsonb_agg(z->>'address') from jsonb_array_elements((public.agent_diary_get(e4))->'homes') z) = '["12 Rb Seal Road", "14 Rb Seal Road"]' and (select jsonb_agg(z->>'id') from jsonb_array_elements((public.agent_diary_get(e3))->'homes') z) = jsonb_build_array(p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the homes it is about: a lead''s home counts'); end if;
  if coalesce((public.agent_diary_seal_offers(p1) = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing is offered before it sells'); end if;
  begin perform public.agent_diary_seal_later(p1); bad := bad || E'\n' || upper('not now, before it sells') || ' WAS ALLOWED'; exception when others then if position('isn''t sold' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not now, before it sells') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  update public.properties set stage = 'under_offer', stage_at = now() - interval '3 hours' where id = p1; if coalesce((public.agent_diary_seal_offers(p1) = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor under offer'); end if;
  update public.properties set stage = 'sold', stage_at = now() - interval '2 hours' where id = p1; r := public.agent_diary_seal_offers(p1);
  if coalesce((jsonb_array_length(r) = 1 and (r->0->>'open')::int = 2 and r->0->>'stage' = 'sold' and not (r->0->>'later')::boolean and r->0->>'address' = '12 Rb Seal Road'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('offered once it is unconditional: the lead''s entry and the shared one'); end if;
  if coalesce((public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p1)) and not public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('on Home too, and only that home'); end if;
  if coalesce(((select count(*) from public.crm_communications where id in (e3, e4, e5) and sealed_at is null) = 3), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nothing was sealed by it'); end if;
  r := public.agent_diary_list(jsonb_build_object('property', p1, 'filter', 'open')); if coalesce((jsonb_array_length(r->'entries') = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the list of open ones'); end if;
  if coalesce((jsonb_array_length((public.agent_diary_list(jsonb_build_object('property', p1)))->'entries') = 5), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the whole list still has the sealed ones and the corrections'); end if;
  r := public.agent_diary_seal_later(p1); r := public.agent_diary_seal_later(p1); if coalesce((not r @> jsonb_build_array(jsonb_build_object('id', p1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not now'); end if;
  if coalesce(((select count(*) from public.property_events where property_id = p1 and kind = 'diary_seal_later') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('said once is kept once'); end if;
  r := public.agent_diary_seal_offers(p1); if coalesce(((r->0->>'later')::boolean and (r->0->>'open')::int = 2), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its own page still has it'); end if;
  update public.properties set stage = 'settled', stage_at = clock_timestamp() where id = p1; if coalesce((public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('asked once more at settlement'); end if;
  r2 := public.agent_diary_seal((select jsonb_agg(jsonb_build_object('id', z->>'id', 'seen', z->>'seen')) from jsonb_array_elements((public.agent_diary_list(jsonb_build_object('property', p1, 'filter', 'open')))->'entries') z));
  if coalesce(((r2->>'sealed')::int = 2 and public.agent_diary_seal_offers(p1) = '[]' and (select sealed_at is null from public.crm_communications where id = e5)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sealed together, and it isn''t offered again'); end if;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb after settlement', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1)))); if coalesce(((public.agent_diary_seal_offers(p1)->0->>'open')::int = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one written after is offered on its own'); end if;

  -- 11. everything that already worked: a touch from the lead page, an entry of Claude's he keeps, a home that took over
  r := public.agent_lead_touch(l1, '{"channel":"call","summary":"Rb a touch"}'); if coalesce((r->>'sealed_at' is null and r->>'summary' = 'Rb a touch'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a touch is an open entry'); end if;
  if coalesce(((public.agent_diary_edit((r->>'id')::uuid, '{"words":"Rb a touch, put right"}', '{"words":"Rb a touch"}', gen_random_uuid())->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and can be put right'); end if;
  delete from public.crm_communication_links where contact_id = ned; update public.crm_communication_links set contact_id = ned where contact_id = mary; if coalesce(((public.agent_diary_get(e1))->>'sealed_at' is not null and (public.agent_diary_get(e1))->'tags' @> jsonb_build_array(jsonb_build_object('id', ned))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a person joined to another: the sealed entry follows, still sealed'); end if;
  -- 12. deleting an open entry: as if it had never been written, everywhere; and put back, exactly as it was
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Dot Sample', 'Rb Dot Sample') returning id into dot;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Eve Sample', 'Rb Eve Sample') returning id into eve;
  insert into public.properties (address) values ('16 Rb Seal Road') returning id into p3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '16 Rb Seal Road', p3, dot) returning id into l2;
  r := public.agent_lead_touch(l2, '{"channel":"letter","summary":"Rb wrote to her","at":"2026-11-02"}'); e2 := (r->>'id')::uuid; x := (select last_contacted_at::text from public.crm_contacts where id = dot);
  was := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot) , public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  r := public.agent_lead_touch(l2, '{"channel":"call"}'); e1 := (r->>'id')::uuid; update public.crm_contacts set updated_at = updated_at where id = dot;
  now2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  if coalesce(((select last_contacted_at from public.crm_contacts where id = dot) = (select occurred_at from public.crm_communications where id = e1) and now2->0 <> was->0 and now2->1 <> was->1 and now2->5 <> was->5 and now2->6 <> was->6 and now2->7 <> was->7), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a call tapped by mistake shows everywhere'); end if;
  links0 := (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e1); row0 := (select to_jsonb(z) from public.crm_communications z where z.id = e1);
  r := public.agent_diary_get(e1); if coalesce(((r->>'deletable')::boolean and r->>'deleted_at' is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an open entry can be deleted'); end if;
  r2 := public.agent_diary_delete(e1, md5('x')); if coalesce((not (r2->>'deleted')::boolean and (r2->>'changed')::boolean and (select removed_at is null from public.crm_communications where id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed since he saw it: not deleted'); end if;
  r2 := public.agent_diary_delete(e1, null); if coalesce(((r2->>'changed')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor when it doesn''t say what he saw'); end if;
  r2 := public.agent_diary_delete(e1, r->>'seen'); if coalesce(((r2->>'deleted')::boolean and r2->'entry'->>'deleted_at' is not null and not (r2->'entry'->>'editable')::boolean and not (r2->'entry'->>'deletable')::boolean and not (r2->'entry'->>'to_seal')::boolean and r2->'entry'->'tags' = r->'tags'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleted, and its own page still says who and where'); end if;
  if coalesce(((select last_contacted_at::text from public.crm_contacts where id = dot) = x), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('last in touch is the letter again'); end if;
  was2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  for n in 0 .. 7 loop
    if coalesce(((case when n = 5 then (was2->n) - 'deleted' = (was->n) - 'deleted' else regexp_replace((was2->n)::text, '"updated_at": "[^"]*"', '', 'g') = regexp_replace((was->n)::text, '"updated_at": "[^"]*"', '', 'g') end)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('as if it was never tapped: ' || (array['the lead', 'the person', 'the pipeline', 'People', 'the home', 'the Diary', 'search', 'the open count'])[n + 1]); end if;
  end loop;
  r := public.agent_diary_list('{"filter":"deleted"}'); if coalesce(((r->>'deleted')::int >= 1 and r->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and not r->'entries' @> jsonb_build_array(jsonb_build_object('id', e2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the list of deleted ones'); end if;
  if coalesce(((public.agent_diary_list('{"filter":"deleted","q":"Rb Dot"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and not (public.agent_diary_list('{"q":"Rb Dot"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e1))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('found by name there, and nowhere else'); end if;
  -- nothing goes on it while it is deleted
  begin perform public.agent_diary_edit(e1, '{"words":"x"}', '{"words":""}', v1); bad := bad || E'\n' || upper('changing a deleted entry') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changing a deleted entry') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', eve))); bad := bad || E'\n' || upper('tagging one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('tagging one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"Who?","answer":"Eve"}]'); bad := bad || E'\n' || upper('answering on one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('answering on one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_personal(e1, gen_random_uuid(), 'x'); bad := bad || E'\n' || upper('a private note on one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a private note on one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_account_edit(e1, null, 'Rb x', md5('x')); bad := bad || E'\n' || upper('an account of one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an account of one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.diary_ai_inputs(e1); bad := bad || E'\n' || upper('the AI reading one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the AI reading one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'x', 'corrects', e1)); bad := bad || E'\n' || upper('correcting one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('correcting one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', public.diary_seen(e1)))); if coalesce(((r->>'sealed')::int = 0 and r->'changed' = jsonb_build_array(e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sealing one, from a page left open'); end if;
  begin execute format('update public.crm_communications set summary = ''x'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, a deleted entry''s words') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, a deleted entry''s words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set removed_at = null, removed_by = null, removed_kept = null, summary = ''x'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, putting it back with other words') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, putting it back with other words') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set removed_kept = ''{}'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, what is kept to go back on') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, what is kept to go back on') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set removed_at = null, removed_by = null, removed_kept = null, sealed_at = now(), sealed_by = ''x'' where id = %L', e1); bad := bad || E'\n' || upper('the owner, back and sealed at once') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, back and sealed at once') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('delete from public.crm_communications where id = %L', e1); bad := bad || E'\n' || upper('the owner, dropping the row') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, dropping the row') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r2 := public.agent_diary_delete(e1, null); if coalesce(((r2->>'deleted')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same tap twice is one'); end if;
  -- back
  r2 := public.agent_diary_put_back(e1); if coalesce(((r2->>'back')::boolean and r2->'entry'->>'deleted_at' is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('put back'); end if;
  if coalesce((links0 = (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e1) and row0 = (select to_jsonb(z) from public.crm_communications z where z.id = e1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('to the letter'); end if;
  was2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  if coalesce((regexp_replace(was2::text, '"updated_at": "[^"]*"', '', 'g') = regexp_replace(now2::text, '"updated_at": "[^"]*"', '', 'g')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and everything shows it as it did'); end if;
  r2 := public.agent_diary_put_back(e1); if coalesce(((r2->>'back')::boolean and (select count(*) from public.crm_communication_links where communication_id = e1) = jsonb_array_length(links0)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('twice is once'); end if;
  -- the phone sends its first save again after he deleted it: it stays deleted
  r := public.agent_diary_add(jsonb_build_object('client_key', k2, 'channel', 'call', 'words', 'Rb twice', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot)))); r2 := public.agent_diary_delete((r->>'id')::uuid, r->>'seen');
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k2, 'channel', 'call', 'words', 'Rb twice', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot)))); if coalesce((r2->>'id' = r->>'id' and r2->>'deleted_at' is not null and (r2->>'existing')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a late resend of one he deleted doesn''t bring it back'); end if;

  -- its corrections go and come back with it; one he deleted before stays deleted; the account knows
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb corr one', 'corrects', e2)); c1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb corr two', 'corrects', e2)); c2 := (r->>'id')::uuid;
  r := public.agent_diary_get(e2); s1 := r->>'seen'; b := r->'corrections';
  r2 := public.agent_diary_delete(c1, (select z->>'seen' from jsonb_array_elements(b) z where z->>'id' = c1::text)); r := public.agent_diary_get(e2);
  if coalesce(((r2->>'deleted')::boolean and jsonb_array_length(r->'corrections') = 1 and r->>'seen' <> s1 and jsonb_array_length((public.diary_ai_inputs(e2))->'corrections') = 1), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction deleted on its own'); end if;
  a1 := public.diary_account_save(e2, r->>'basis', 0, 'Rb account.', '[]', '[]', 'rb'); r := public.agent_diary_account_approve(a1);
  a1 := public.diary_account_save(e2, r->>'basis', 1, 'Rb account again.', '[]', '[]', 'rb'); n := (public.agent_diary_list('{}')->>'to_approve')::int;
  r2 := public.agent_diary_delete(e2, (public.agent_diary_get(e2))->>'seen'); if coalesce(((r2->>'deleted')::boolean and (select count(*) from public.crm_communications where id in (e2, c1, c2) and removed_at is not null) = 3 and jsonb_array_length(r2->'entry'->'corrections') = 1 and not exists (select 1 from public.crm_communication_links where communication_id in (e2, c1, c2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry and the correction under it go together'); end if;
  if coalesce(((public.agent_diary_list('{}')->>'to_approve')::int = n - 1 and not (public.agent_diary_list('{"filter":"to_approve"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its account isn''t waiting for him'); end if;
  begin perform public.agent_diary_account_approve(a1); bad := bad || E'\n' || upper('approving the account of one') || ' WAS ALLOWED'; exception when others then if position('has been deleted' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('approving the account of one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r := public.agent_diary_list('{"filter":"deleted"}'); if coalesce((r->'entries' @> jsonb_build_array(jsonb_build_object('id', e2)) and not r->'entries' @> jsonb_build_array(jsonb_build_object('id', c2))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('listed once, with its correction under it'); end if;
  begin perform public.agent_diary_put_back(c1); bad := bad || E'\n' || upper('a correction whose entry is deleted') || ' WAS ALLOWED'; exception when others then if position('Put that back first' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a correction whose entry is deleted') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  r2 := public.agent_diary_put_back(e2); if coalesce((jsonb_array_length(r2->'entry'->'corrections') = 1 and (select removed_at is not null from public.crm_communications where id = c1) and (select removed_at is null from public.crm_communications where id = c2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('back with the one that went with it, not the one he deleted before'); end if;
  if coalesce(((public.agent_diary_account_approve(a1))->>'approved_at' is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and its account stands'); end if;
  r2 := public.agent_diary_put_back(c1); r := public.agent_diary_get(e2); if coalesce((r->>'seen' = s1 and (r->>'approved_stale')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('that one back too, and the approved account says so'); end if;
  -- sealed: never
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', c1, 'seen', public.diary_seen(c1)))); r := public.agent_diary_get(e2);
  if coalesce(((r2->>'sealed')::int = 1 and not (r->>'deletable')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not one with a sealed correction'); end if; begin perform public.agent_diary_delete(e2, r->>'seen'); bad := bad || E'\n' || upper('deleting that') || ' WAS ALLOWED'; exception when others then if position('A correction under this entry is sealed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleting that') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_delete(c1, public.diary_seen(c1)); bad := bad || E'\n' || upper('deleting a sealed correction') || ' WAS ALLOWED'; exception when others then if position('This entry is sealed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleting a sealed correction') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute format('update public.crm_communications set removed_at = now(), removed_by = ''x'', removed_kept = ''{}'' where id = %L', c1); bad := bad || E'\n' || upper('the owner, deleting a sealed one') || ' WAS ALLOWED'; exception when others then if position('cannot be changed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner, deleting a sealed one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('email', 'out', now(), 'Rb sent a report', 'area_report') returning id into e3;
  r := public.agent_diary_get(e3); if coalesce((not (r->>'deletable')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not a line the portal filed'); end if; begin perform public.agent_diary_delete(e3, r->>'seen'); bad := bad || E'\n' || upper('deleting that') || ' WAS ALLOWED'; exception when others then if position('The portal filed this line' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('deleting that') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin perform public.agent_diary_delete(gen_random_uuid(), 'x'); bad := bad || E'\n' || upper('one that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Entry not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin perform public.agent_diary_put_back(gen_random_uuid()); bad := bad || E'\n' || upper('putting back one that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Entry not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('putting back one that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- its reminder: goes and comes back while it is still to do and as he wrote it; one done stays
  add := jsonb_build_object('channel', 'call', 'words', 'Rb with a step', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'lead', 'id', l2)), 'step', jsonb_build_object('title', 'Rb send the letter', 'due_on', to_char(nz + 3, 'YYYY-MM-DD')));
  r := public.agent_diary_add(add || jsonb_build_object('client_key', gen_random_uuid())); e4 := (r->>'id')::uuid; row0 := (select to_jsonb(t) from public.crm_tasks t where t.communication_id = e4);
  r2 := public.agent_diary_delete(e4, r->>'seen'); if coalesce((row0->>'lead_id' = l2::text and not exists (select 1 from public.crm_tasks where communication_id = e4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its reminder goes with it'); end if;
  r2 := public.agent_diary_put_back(e4); if coalesce(((select to_jsonb(t) from public.crm_tasks t where t.communication_id = e4) = row0 and r2->'entry' = r - 'existing' - 'differs'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and comes back, all of it'); end if;
  r2 := public.agent_diary_delete(e4, r->>'seen'); insert into public.crm_tasks (title, due_at, lead_id, source) values ('Rb another step', now(), l2, 'lead');
  r2 := public.agent_diary_put_back(e4); if coalesce(((select lead_id is null and contact_id = dot from public.crm_tasks where communication_id = e4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('beside its entry, when the lead has another waiting by then'); end if;
  update public.crm_tasks set done_at = now() where communication_id = e4; r2 := public.agent_diary_delete(e4, r->>'seen'); if coalesce(((select done_at is not null from public.crm_tasks where communication_id = e4)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one done stays done'); end if;

  -- what happened to its records while it was deleted: a person joined to another, a home gone for good
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'person', 'id', eve), jsonb_build_object('kind', 'property', 'id', p2)))); e5 := (r->>'id')::uuid;
  insert into public.properties (address) values ('18 Rb Seal Road') returning id into p4; r := public.agent_diary_tags(e5, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'person', 'id', eve), jsonb_build_object('kind', 'property', 'id', p4)));
  r2 := public.agent_diary_delete(e5, r->>'seen');
  update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', dot) where id = eve; delete from public.properties where id = p4;
  r2 := public.agent_diary_put_back(e5); if coalesce(((select count(*) from public.crm_communication_links where communication_id = e5 and contact_id = dot) = 1 and not exists (select 1 from public.crm_communication_links where communication_id = e5 and contact_id = eve)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('about the one the other was joined to, once'); end if;
  if coalesce((r2->'entry'->'tags' @> '[{"kind":"property","id":null,"label":"18 Rb Seal Road","removed":true}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and a home gone for good leaves its name'); end if;

  -- "last in touch" and an area report not sent after all: worked out from what stands, whatever was deleted, moved or put back in between
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Gus Sample', 'Rb Gus Sample') returning id into ned;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'letter', 'on', '2026-11-02', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)))); s1 := (r->>'happened_at');
  for n in 1 .. 3 loop
    r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', d3, 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)))); e4 := (r->>'id')::uuid;
    if n = 2 then r2 := public.agent_diary_delete(e4, r->>'seen'); end if;
    insert into public.area_reports (contact_id, kind, status, started_from, slug, token_hash) values (ned, 'buyer', 'ready', 'person', 'rb-test-' || n, md5('rb' || n) || md5('rc' || n)) returning id into a1; perform public.agent_area_report_sent(a1, 'text', true);
    if coalesce(((select last_contacted_at = (select sent_at from public.area_reports where id = a1) from public.crm_contacts where id = ned)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a report sent is being in touch, ' || n); end if;
    if n = 1 then r2 := public.agent_diary_delete(e4, r->>'seen'); elsif n = 2 then r2 := public.agent_diary_put_back(e4); else r2 := public.agent_diary_edit(e4, jsonb_build_object('day', '2026-11-20'), jsonb_build_object('day', d3), v1); end if;
    perform public.agent_area_report_sent(a1, null, false);
    if coalesce(((select last_contacted_at from public.crm_contacts where id = ned) = case n when 1 then s1::timestamptz else (select occurred_at from public.crm_communications where id = e4) end), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not sent after all: ' || (array['the letter, not the call he deleted', 'the call he put back', 'the call where he moved it to'])[n]); end if;
    if n = 2 then r2 := public.agent_diary_delete(e4, (public.agent_diary_get(e4))->>'seen'); end if;
  end loop;
  if coalesce(((select proacl::text from pg_proc where oid = 'public.agent_area_report_sent(uuid,text,boolean)'::regprocedure) is not distinct from nullif(substr(f0->>'agent_area_report_sent(uuid,text,boolean)', 33), '') and (select proacl::text from pg_proc where oid = 'public.search_rows()'::regprocedure) is not distinct from nullif(substr(f0->>'search_rows()', 33), '')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the two with a line put in keep who may call them'); end if;
  -- tapped on the wrong person, the tag put right, then deleted: neither keeps it
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Hal Sample', 'Rb Hal Sample') returning id into eve;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', eve)))); r := public.agent_diary_tags((r->>'id')::uuid, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)));
  r2 := public.agent_diary_delete((r->>'id')::uuid, r->>'seen'); if coalesce(((r2->>'deleted')::boolean and (select last_contacted_at is null from public.crm_contacts where id = eve)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the wrong person isn''t left with the date of it'); end if;

  -- a meeting saved with Contact chips: only the entry goes, and its one row comes back whole
  r := public.agent_met_save(jsonb_build_object('client_key', 'rbdelmeeting1', 'how', 'Door knock', 'who', 'Neighbour', 'name', 'Rb Flo Sample', 'address', '20 Rb Seal Road', 'owns', true)); e3 := (r->>'id')::uuid; mary := (r->>'contact_id')::uuid; x := public.met_owned_at(mary, (r->>'property_id')::uuid)::text;
  links0 := (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e3);
  r2 := public.agent_diary_delete(e3, (public.agent_diary_get(e3))->>'seen'); if coalesce(((r2->>'deleted')::boolean and (select last_contacted_at is null and archived_at is null from public.crm_contacts where id = mary) and exists (select 1 from public.crm_property_links where contact_id = mary and role = 'owner' and is_current)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a meeting: the person and their home stay'); end if;
  r2 := public.agent_diary_put_back(e3); if coalesce((links0 = (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e3) and public.met_owned_at(mary, (r->>'property_id')::uuid)::text = x), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and back on its one row, with when they said they own it'); end if;

  if coalesce((sig0 = (select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) from public.signatures)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature touched'); end if;
  raise exception 'ROLLBACK % passed%', n_ok, case when bad = '' then '' else ', FAILED:' || bad end;
end $t$;
