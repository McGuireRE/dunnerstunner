-- Undoes 123. Put the old page back first. Nothing made with it is lost: the homes, sellers, offers, drafts and signed records stay, and an agreement made in Doc signer is
-- then an ordinary offer on its home. The two columns go only if nothing is kept in them; otherwise they stay as they are, read by nothing (and doc can still never be
-- changed on a Doc signer agreement outside the functions, by guard_offer's own rule for every offer).
set local lock_timeout = '5s';
drop trigger guard_doc_facts on public.offer_draft_approvals;
drop trigger guard_doc_facts on public.offer_signings;
do $x$ declare d text; c text := E'    if new.doc is not null then raise exception ''An agreement is started in Doc signer''; end if;   -- 123\n'; a int; b int; begin
  d := replace(pg_get_functiondef('public.guard_offer()'::regprocedure), c, '');
  a := position(E'  -- 123: the mark that it was made in Doc signer' in d); b := position(E'  if new.submission is distinct from old.submission and old.submission is not null then' in d);
  if a = 0 or b < a then raise exception 'guard_offer has been changed again since 123. Nothing was undone: take its lines out by hand'; end if;
  execute left(d, a - 1) || substr(d, b);
  execute replace(pg_get_functiondef('public.timeline_signs(uuid)'::regprocedure), ' and (o.doc is null or (o.doc->>''kind'' = ''sale'' and public.doc_listed(p_property))) and', ' and');
end $x$;
create or replace function public.is_property_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role <> 'former' and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email','')))))
    or exists (select 1 from public.agreements a where a.property_id = pid and a.status not in ('ended','cancelled') and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = pid and pl.status <> 'closed'
               and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
               and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email','')))));
$$;
drop function public.agent_doc_home(uuid, text), public.agent_doc_read(uuid, uuid), public.agent_doc_save(uuid, uuid, jsonb, jsonb), public.agent_doc_offer(uuid, jsonb, uuid), public.agent_doc_drop(uuid),
  public.guard_doc_facts(), public.doc_row(uuid, uuid), public.doc_print(uuid, uuid), public.doc_facts_now(uuid, uuid), public.doc_listed(uuid);
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.guard_offer()'::regprocedure)) <> 'e7712193d88c156648eb376c65f671be' then raise exception 'guard_offer has been changed again since 123. Nothing was undone: take its lines out by hand'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.is_property_party(uuid)'::regprocedure)) <> '62dbf513444b28f5c14bc17d0564f948' then raise exception 'is_property_party did not come back as it was'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.timeline_signs(uuid)'::regprocedure)) <> '714cd63c557dc5d0513b7763b294eb46' then raise exception 'timeline_signs has been changed again since 123. Nothing was undone: take its line out by hand'; end if;
  if not exists (select 1 from public.property_offers where doc is not null) then alter table public.property_offers drop column doc; end if;
  if not exists (select 1 from public.properties where doc_draft is not null) then alter table public.properties drop column doc_draft; end if;
end $x$;
