-- Undoes 134: both functions go back to what 128 left. Put the old page back FIRST, then run this. Before 128's undo, if that goes too. No row is touched: a
-- set that had some of each goes by its mode, so every question on it can be skipped; one with every question required stays that way.
set local lock_timeout = '5s';
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.ask_set(jsonb)', '5e62ff8063882c6e859bfb9e01c2e15f', '', $b$  dm := to_jsonb(md = 'must');   -- 134: what a question that doesn't say takes
$b$, ''),
    ('public.ask_set(jsonb)', '', '', $b$'qs', (select jsonb_agg(case when e->'keep' = 'true'::jsonb then e else e || jsonb_build_object('must', dm) end order by i) from jsonb_array_elements(std) with ordinality as a(e, i))); end if;$b$, $a$'qs', std); end if;$a$),
    ('public.ask_set(jsonb)', '', '', $b$, 'must', case when jsonb_typeof(q->'must') = 'boolean' then q->'must' else dm end);$b$, ');'),
    ('public.ask_set(jsonb)', '', '', $b$jsonb_agg(e || jsonb_build_object('off', true, 'must', dm) order by i)$b$, $a$jsonb_agg(e || '{"off":true}'::jsonb order by i)$a$),
    ('public.ask_set(jsonb)', '', '', $b$  if md <> 'none' then select case bool_and(e->'must' = 'true'::jsonb) when true then 'must' when false then 'skip' else md end into md from jsonb_array_elements(body) e where e->'off' = 'false'::jsonb; end if;
$b$, ''),
    ('public.ask_set(jsonb)', '', '48aff6adf64ba3faf3fd09eab40d1728', $b$ dm jsonb;
begin$b$, $a$
begin$a$),
    ('public.ask_face(jsonb,boolean)', 'f1bc72ae10dc7926eee9a280de6c7876', '20d3c6b6f58f7960bcc0b915d0986a0e', $b$ || case when q ? 'must' then jsonb_build_object('must', q->'must') else '{}'::jsonb end;$b$, ';')
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '134 undo: % has changed since. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '134 undo: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '134 undo: % did not come back as it was', r.fn; end if;
  end loop;
end $x$;
