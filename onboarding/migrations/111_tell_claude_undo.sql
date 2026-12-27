-- Undo of 111 (Tell Claude). Turns Claude off, puts the three split functions back word for word (checked against the text they had), and takes 111's
-- functions away. The three tables stay, closed to everyone, because claude_filings holds the words of the notes Claude filed: nothing said is lost.
-- (So 111 can't be run a second time as it stands: its three create table lines would stop it. Take those, their indexes and nothing else out first.)
-- Put the old page back first (the page before 111 doesn't call these), and delete the tell-claude function.
do $undo$
declare d text; r record; g constant text := E'  if not public.is_agent() then raise exception ''Agent only''; end if;\n';
begin
  update public.claude_connections set off_at = now(), off_why = 'tim' where off_at is null;
  for r in select * from (values ('agent_lead_person', 'lead_person_do', 'public.lead_person_do(uuid, jsonb)', 'public.agent_lead_person(uuid, jsonb)', 'f9586ec04d499dbae1cab9de9b7ef1f4'),
      ('agent_lead_create', 'lead_create_do', 'public.lead_create_do(jsonb)', 'public.agent_lead_create(jsonb)', '6a5dcc536f8c654b4aedb98d62ed6166'),
      ('agent_person_reach', 'person_reach_do', 'public.person_reach_do(uuid)', 'public.agent_person_reach(uuid)', '6af5c6b60a30976bd3469828eb064518')) v(was, inner_name, sig, sig0, print) loop
    d := pg_get_functiondef(r.sig::regprocedure);
    d := replace(d, 'public.lead_person_do(', 'public.agent_lead_person(');
    d := replace(d, 'FUNCTION public.' || r.inner_name || '(', 'FUNCTION public.' || r.was || '(');
    d := regexp_replace(d, E'\nbegin\n', E'\nbegin\n' || g);   -- the first one only: the check goes back where it was
    execute d;
    if (select md5(prosrc) from pg_proc where oid = r.sig0::regprocedure) <> r.print then raise exception '% did not come back as it was', r.was; end if;
  end loop;
  for r in select p.oid::regprocedure as sig from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'claude\_%' or p.proname like 'agent\_claude\_%' or p.proname in ('lead_create_do', 'lead_person_do', 'person_reach_do')) loop
    execute format('drop function %s cascade', r.sig);
  end loop;
end $undo$;
