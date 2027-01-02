-- Undoes 139: back to the 24 questions of 128 and 134. Put the old page back FIRST, then reload every device Tim has it open on
-- (a page still open from 139 would save a shorter list that the older rule reads as the longer one), then run this; before 138's, 134's or 128's undo, if those go too.
-- It stops if an appraisal, sent or not, holds the shorter list: the old page can't ask it, and a sent copy is never changed. Before the first one is sent, tap "Go back to your defaults" on a
-- draft to take it off. His defaults go back to the questions he had before. Answers already given stay on file.
set local lock_timeout = '5s';
do $x$
declare r record; d text; n int;
begin
  select count(*) into n from public.appraisal_views where asks->'v' = '2'::jsonb;
  if n > 0 then raise exception '139 undo: % appraisal(s) hold the shorter list, so the old page couldn''t ask their questions. Leave 139 on', n; end if;
  update public.signup_settings set asks = coalesce(asks->'was', '{}'::jsonb) where id and asks->'v' = '2'::jsonb;
  for r in select * from (values
    ('public.vendor_appraisal_read(uuid,integer)', '44da7dfa7abf1b08898bf3aacedde55d', 'd8f9e4e8ed93d31d8b69e238805db7c3', $b$    -- 139: only whether something is asked before page one, so that page isn't shown first. A seller's own copy only
    'asks_open', role = 'seller' and public.ask_look(s) and exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), false)->'qs') q where v.id = s.appraisal_id and q->>'gate' = 'open'),
    'role', role, 'earlier', early,   -- 092$b$, $a$    'role', role, 'earlier', early,   -- 092$a$),
    ('public.vendor_ask_gate(uuid,jsonb)', 'e6c781316026ba5586b9ed71ee201880', '5df2d83046d34caacc39f6f9ba6f7348', $b$not in ('open', 'price', 'campaign', 'others')$b$, $a$not in ('price', 'campaign', 'others')$a$),
    ('public.ask_gate_put(uuid,jsonb)', 'db77a2ec076af59b441becc1f1215a2c', 'df1f08af2bc608f31a798f97f6900ca0', $b$if gt in ('open', 'price', 'campaign',$b$, $a$if gt in ('price', 'campaign',$a$),
    ('public.agent_ask_save(uuid,jsonb)', 'a82f2031cd6de9ff66f650df7ffec772', '28c207233a52789362c0aecc72fe79a9', $b$  if p is not null and p->'v' is distinct from '2'::jsonb and (v.asks is null or v.asks->'v' = '2'::jsonb) then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  update public.appraisal_views set asks = p where$b$, $a$  update public.appraisal_views set asks = p where$a$),
    ('public.agent_ask_defaults_save(jsonb)', '5ac511695dd1f02765f62c53fe869209', '', $b$set asks = s || jsonb_build_object('was', case when asks->'v' = '2'::jsonb then coalesce(asks->'was', '{}'::jsonb) else asks end), updated_by$b$, $a$set asks = s, updated_by$a$),
    ('public.agent_ask_defaults_save(jsonb)', '', '58fc39e2b11bc67149c734c5e48c75a3', $b$if p->'v' is distinct from '2'::jsonb then raise exception 'The questions have changed since this page was opened. Reload it first'; end if;   -- 139
  bad := public.ask_problem(p);$b$, $a$bad := public.ask_problem(p);$a$),
    ('public.ask_answer(jsonb,jsonb)', '285dd58695e31c924daf4c45784d1f52', '', $b$'FM999,999,999')); end if;
    end if;
    m := left(case when jsonb_typeof(v->'more') = 'string' then btrim(v->>'more', E' \t\n\r') else '' end, 1900);   -- 139: a few words beside the figure
    if m <> '' then o := o || jsonb_build_object('more', m, 'text', coalesce(o->>'text' || '. ', '') || m); end if;$b$, $a$'FM999,999,999')); end if;
    end if;$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '', $b$then o := o || jsonb_build_object('choice', c);
      if v->>'was' <> c and exists (select 1 from jsonb_array_elements(q->'choices') e where e->'t' = v->'was') then o := o || jsonb_build_object('was', v->'was'); end if;   -- 139: what they said the first time
    elsif q->'other'$b$, $a$then o := o || jsonb_build_object('choice', c); elsif q->'other'$a$),
    ('public.ask_answer(jsonb,jsonb)', '', '0e5d802c6e8ed0f0a3bf97ed3b68ea97', $b$n numeric; m text;
begin$b$, $a$n numeric;
begin$a$),
    ('public.ask_problem(jsonb)', '5be98b2e2230680c941306340f98f23f', 'aa2f543e607e1914d60dd4c81a84610f', $b$select q->'lead' as x union all select q->'again' union all select q->'link'->'lead' union all select q->'link'->'text' union all select q->'text'$b$, $a$select q->'lead' as x union all select q->'text'$a$),
    ('public.ask_face(jsonb,boolean)', '8cc2b28c13b459488216af51f79e034b', 'f1bc72ae10dc7926eee9a280de6c7876', $b$none boolean;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_face2(p, p_tim); end if;   -- 139$b$, $a$none boolean;
begin$a$),
    ('public.ask_set(jsonb)', '5e6714981b0a2676ab9c5bb665716cd1', '5e62ff8063882c6e859bfb9e01c2e15f', $b$md text; dm jsonb;
begin
  if jsonb_typeof(p) = 'object' and p->'v' = '2'::jsonb then return public.ask_set2(p); end if;   -- 139$b$, $a$md text; dm jsonb;
begin$a$)
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '139 undo: % has changed since. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '139 undo: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '139 undo: % did not come back as it was', r.fn; end if;
  end loop;
end $x$;
create or replace function public.ask_defaults() returns jsonb language sql stable security definer set search_path = public as $f$ select public.ask_set((select asks from public.signup_settings where id)) $f$;
drop function public.ask_face2(jsonb, boolean); drop function public.ask_up(jsonb); drop function public.ask_set2(jsonb); drop function public.ask_choices(jsonb, text); drop function public.ask_std2();
delete from public.qa_questions q where key = 'pri_o_offer' and not exists (select 1 from public.qa_answers a where a.question_key = q.key);
