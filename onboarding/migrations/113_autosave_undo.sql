-- Undo of 113 (saving as you type). Put the old page back first: the page before 113 calls none of these. Any visit still open has its line written
-- into the person's history, so nothing he typed goes unrecorded, then 113's functions, its line in 097's double_known and its one table go. Nothing else was changed by it.
do $undo$   -- one statement, so all of it happens or none of it
declare v public.crm_keep_visits; r record; def text := pg_get_functiondef('public.double_known(text)'::regprocedure);
begin
  lock table public.crm_keep_visits in access exclusive mode;   -- a save under way finishes first, so its line is written too
  for v in select * from public.crm_keep_visits order by last_at loop perform public.keep_visit_line(v); end loop;
  execute regexp_replace(def, E'\\n    \\(''person'', ''crm_keep_visits\\.contact_id''[^\\n]*', '');
  if (select count(*) from public.double_known('person') d where d.col like 'crm\_keep%') <> 0 then raise exception '113: its line is still in double_known'; end if;
  for r in select p.oid::regprocedure as sig from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('keep_text', 'keep_stale', 'keep_changed', 'keep_wants', 'keep_wanted', 'keep_lead_now', 'agent_lead_keep', 'keep_visit_line', 'keep_visit_put', 'keep_visits_end', 'keep_visits_old',
      'keep_person_want', 'keep_person_now', 'agent_person_keep', 'agent_person_keep_done', 'keep_home_now', 'agent_profile_keep', 'agent_appraisal_keep', 'agent_appraisal_template_keep', 'agent_agreement_keep') loop
    execute format('drop function %s', r.sig);
  end loop;
  drop table public.crm_keep_visits;
end $undo$;
