-- Leaders roster their own group's duties, tick what their people can do, and add member-level people (no login: an admin adds that).
-- Leaders add, change and remove their own group's dated events (kind 'special' with a group_id). Sundays and whole-church
-- special services stay with admins. Existing rules are altered in place; nothing is dropped.
alter policy ins on public.slots with check (public.leads_role(role_id));
alter policy del on public.slots using (public.leads_role(role_id));
alter policy ins on public.person_roles with check (public.is_admin() or person_id in (select public.me_ids()) or public.leads_role(role_id));
alter policy del on public.person_roles using (public.is_admin() or person_id in (select public.me_ids()) or public.leads_role(role_id));
alter policy ins on public.people with check (public.is_admin() or (public.is_leader() and level = 'member'));
alter policy ins on public.services with check (public.is_admin() or (kind = 'special' and group_id is not null and public.leads_group(group_id)));
alter policy upd on public.services using (public.is_admin() or (kind = 'special' and group_id is not null and public.leads_group(group_id)))
  with check (public.is_admin() or (kind = 'special' and group_id is not null and public.leads_group(group_id)));
alter policy del on public.services using (public.is_admin() or (kind = 'special' and group_id is not null and public.leads_group(group_id)));
revoke execute on function public.site_list() from public, anon, authenticated;
