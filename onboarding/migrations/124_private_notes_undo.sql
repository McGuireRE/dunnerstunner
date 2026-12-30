-- Undo of 124. Put the old page back first. His notes go back into config, where the old page looks for them AND an owner's own page is sent them again: so only if the
-- new table itself is the trouble. As any save of his notes always did, it also copies those agreements'
-- address and title onto their property files again. Notes about requests to cancel stay in the history, where they always were.
set local lock_timeout = '5s';
drop trigger agreement_notes_apart on public.agreements;
drop function public.agreement_notes_apart();
update public.agreements a set config = a.config || jsonb_build_object('agent_notes', n.notes) from public.agreement_notes n where n.agreement_id = a.id and n.notes <> '';
drop table public.agreement_notes;
do $x$ declare d text; a text := 'outcome = p_outcome, processed_at'; begin
  d := pg_get_functiondef('public.agent_process_cancellation(uuid,text,text)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'agent_process_cancellation has been changed again since 124. Nothing was undone: take it out by hand'; end if;
  execute replace(d, a, 'outcome = p_outcome, agent_notes = p_notes, processed_at');
  if md5((select prosrc from pg_proc where oid = 'public.agent_process_cancellation(uuid,text,text)'::regprocedure)) <> '13f5c28113924d1b8701c23196df6c40' then
    raise exception 'agent_process_cancellation isn''t as it was before 124. Nothing was undone'; end if;
end $x$;
