-- Undoes 122. Put the old page back first. Nothing kept is lost: the homes, agreements and appraisals made with it stay, as ordinary ones (a basic appraisal not
-- sent yet opens as one whose set-up isn't finished). It stops if a basic appraisal has been sent and could be sent again as an updated version, because the old
-- page would give that update the closing panel: take a copy and ask Tim before going further.
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.appraisal_views where status = 'sent' and setup->'basic' = 'true'::jsonb) then raise exception 'A basic appraisal has been sent, so 122 stays'; end if;
end $x$;
do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), ' and r.setup->''basic'' is distinct from ''true''::jsonb and not exists', ' and not exists');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then
    raise exception 'appraisal_snapshot_build has been changed again since 122. Nothing was undone: take its condition out by hand'; end if;
end $x$;
-- the owners' own functions, as they were
do $x$ declare
  E text[][] := array[
    ['vendor_set_legal(uuid,text)', E'then raise exception ''Invalid choice''; end if;\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) and exists (select 1 from public.agreements where id = a and legal->>''choice'' in (''have'', ''waive'')) then\n    if not exists (select 1 from public.agreements where id = a and legal->>''choice'' = choice) then raise exception ''Someone has already signed this agreement, so the answer about legal advice can''''t change now''; end if;\n    update public.agreements set status = ''sent'' where id = a and status = ''parked''; return;\n  end if;\n'],
    ['vendor_send_to_lawyer(uuid,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) then raise exception ''Someone has already signed this agreement, so it can''''t go to a lawyer from here. Please ring Tim''; end if;\n'],
    ['vendor_send_to_lawyer(uuid,text,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) then raise exception ''Someone has already signed this agreement, so it can''''t go to a lawyer from here. Please ring Tim''; end if;\n'],
    ['vendor_upsert_person(uuid,uuid,text,text,text,text)', E'  perform public.require_open(a);\n', E'  if exists (select 1 from public.agreement_people where agreement_id = a and signed_at is not null) and (pid is null or exists (select 1 from public.agreement_people where id = pid and agreement_id = a\n    and ((legal_name <> '''' and legal_name is distinct from p_legal) or (email <> '''' and user_id is distinct from auth.uid() and lower(email) is distinct from lower(p_email))))) then\n    raise exception ''Someone has already signed this agreement, so who is on it can''''t change now. Please ring Tim''; end if;\n']];
  i int; f regprocedure; d text;
begin
  for i in 1..array_length(E, 1) loop
    f := ('public.' || E[i][1])::regprocedure; d := pg_get_functiondef(f);
    if length(d) - length(replace(d, E[i][3], '')) <> length(E[i][3]) then raise exception '% has been changed again since 122. Nothing was undone: take its words out by hand', E[i][1]; end if;
    execute replace(d, E[i][3], '');
  end loop;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_set_legal(uuid,text)'::regprocedure)) <> 'a537585004acc7c0f2433ed2c444f39f'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text)'::regprocedure)) <> '46c91061383047ff376af37117b9f500'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_send_to_lawyer(uuid,text,text,text,text)'::regprocedure)) <> '95e46cbe825c67c65b60cfb5b58491c6'
    or md5((select prosrc from pg_proc where oid = 'public.vendor_upsert_person(uuid,uuid,text,text,text,text)'::regprocedure)) <> '29cf1a0b43f7ae3709499ca3ffa1d1b1' then
    raise exception 'One of the owners'' own functions has been changed again since 122. Nothing was undone: take its words out by hand'; end if;
end $x$;
drop trigger appraisal_views_basic on public.appraisal_views;
drop function public.appraisal_basic_ready(), public.agent_quick_list(uuid, uuid, text, boolean, jsonb);
