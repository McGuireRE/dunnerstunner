-- TEST ONLY. REMOVE THIS FILE once Pipeline views' own migration (branch claude/project-thread-odo6ut, 080_leads_cards.sql) is on main:
-- then the chain below runs that migration instead. NEVER run on the live project, and never copied into a migration: Pipeline views owns
-- agent_person_tag, agent_tags, the how_met check, crm_tags and crm_contact_tags.
--
-- A local PostgreSQL stand-in of the parts 085 (Contact chips) calls or meets: agent_person_tag(uuid, text, boolean), found or made by
-- its folded name and never twice; and the wider how_met check. It logs nothing (the real one keeps each tag as a change).
-- Chain: tests/timeline2-standin.sql's (to 072, 073, that file, 074), then 076, 075, 077 and 078 as real migrations, then this file.
-- Build: psql -v ON_ERROR_STOP=1 -f this file.
create unique index if not exists crm_tags_folded on public.crm_tags (lower(btrim(regexp_replace(name, '\s+', ' ', 'g'))));
alter table public.crm_contacts drop constraint crm_contacts_how_met_check;
alter table public.crm_contacts add constraint crm_contacts_how_met_check check (how_met is null or how_met in ('spotted', 'letter', 'door_knocking', 'event', 'community_group',
  'referral', 'relationship', 'online', 'sales_report', 'phone', 'open_home', 'other'));

create function public.agent_person_tag(p_contact uuid, p_name text, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')); tg uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(n) < 1 or length(n) > 40 then raise exception 'A tag is 1 to 40 characters'; end if;
  if not exists (select 1 from public.crm_contacts where id = p_contact and archived_at is null) then raise exception 'Person not found'; end if;
  perform pg_advisory_xact_lock(hashtext('tag:' || lower(n)));
  select id into tg from public.crm_tags where lower(btrim(regexp_replace(name, '\s+', ' ', 'g'))) = lower(n);
  if coalesce(p_on, true) then
    if tg is null then insert into public.crm_tags (name) values (n) returning id into tg; end if;
    insert into public.crm_contact_tags (contact_id, tag_id) values (p_contact, tg) on conflict do nothing;
  elsif tg is not null then
    delete from public.crm_contact_tags where contact_id = p_contact and tag_id = tg;
  end if;
  return jsonb_build_object('tag_id', tg, 'name', n, 'on', coalesce(p_on, true));
end $$;
revoke all on function public.agent_person_tag(uuid, text, boolean) from public, anon;
grant execute on function public.agent_person_tag(uuid, text, boolean) to authenticated;
